import AVFoundation
import Foundation

/// Микрофон, который умеет ждать включённым.
@MainActor
protocol StandbyMicrophone: AnyObject {
    var isStandbyRunning: Bool { get }
    var isRecording: Bool { get }
    /// Включать только пока приложение на экране: из фона iOS микрофон не даёт.
    func startStandby() throws
    func stopStandby()
}

/// Дежурство для клавиатуры. Пока микрофон работает, iOS не усыпляет
/// приложение, и оно слышит просьбы клавиатуры. Одной активной аудиосессии
/// мало: на iPhone 15 Pro процесс засыпал сразу после ухода в фон.
///
/// Переключатель в настройках — желание пользователя, `activeUntil` — то, что
/// происходит на самом деле. Срок ограничен, чтобы забытый микрофон выключился.
@MainActor
final class StandbyController: ObservableObject {
    /// Столько дежурим без единой диктовки (решение 29.12.2026).
    static let idleLimit: TimeInterval = 3600

    /// До какого времени дежурим; nil — не дежурим.
    @Published private(set) var activeUntil: Date? {
        didSet { onChange?(activeUntil) }
    }
    /// Срок сменился: о нём должна знать клавиатура.
    var onChange: ((Date?) -> Void)?
    var isActive: Bool { activeUntil != nil }
    /// Микрофон не дался. Отличает неудачу от первых мгновений запуска.
    @Published private(set) var hasFailed = false
    /// Дежурство кончилось само: по сроку или из-за потери микрофона.
    var onEnd: (() -> Void)?

    private let microphone: StandbyMicrophone
    private let now: () -> Date
    private var timer: Task<Void, Never>?
    /// Срок дежурства, которое оборвал звонок.
    private var interruptedUntil: Date?

    init(microphone: StandbyMicrophone, now: @escaping () -> Date = Date.init) {
        self.microphone = microphone
        self.now = now
    }

    /// Начать дежурство или продлить идущее. Зовётся при включении
    /// переключателя и каждый раз, когда приложение выходит на экран.
    func resume() {
        do {
            if !microphone.isStandbyRunning { try microphone.startStandby() }
            hasFailed = false
            prolong()
            DebugLog.write("дежурство до \(activeUntil?.description ?? "-")")
        } catch {
            DebugLog.write("дежурство не включилось: \(error as NSError)")
            end()
            hasFailed = true
        }
    }

    /// Диктовка состоялась: отсчитываем час заново.
    func extend() {
        guard isActive else { return }
        prolong()
    }

    func stop() {
        timer?.cancel()
        timer = nil
        activeUntil = nil
        interruptedUntil = nil
        hasFailed = false
        microphone.stopStandby()
    }

    /// Микрофон отобрали: звонок или смена устройства.
    func microphoneLost() {
        guard isActive, !microphone.isStandbyRunning else { return }
        do {
            try microphone.startStandby()
            DebugLog.write("микрофон дежурства восстановлен")
        } catch {
            DebugLog.write("микрофон дежурства потерян: \(error as NSError)")
            let deadline = activeUntil
            end()
            hasFailed = true
            interruptedUntil = deadline
        }
    }

    /// Звонок закончился. Возвращаем только то дежурство, которое он оборвал,
    /// и на прежний срок: сам по себе микрофон включаться не должен.
    func microphoneReturned() {
        guard let deadline = interruptedUntil, deadline > now() else { return }
        interruptedUntil = nil
        do {
            try microphone.startStandby()
            hasFailed = false
            schedule(until: deadline)
            DebugLog.write("дежурство вернулось после прерывания")
        } catch {
            DebugLog.write("дежурство после прерывания не вернулось: \(error as NSError)")
            microphone.stopStandby()
        }
    }

    func expireIfNeeded() {
        guard let activeUntil, now() >= activeUntil else { return }
        guard !microphone.isRecording else { return prolong() }
        DebugLog.write("дежурство закончилось по сроку")
        end()
    }

    private func end() {
        stop()
        onEnd?()
    }

    private func prolong() {
        schedule(until: now().addingTimeInterval(Self.idleLimit))
    }

    private func schedule(until deadline: Date) {
        interruptedUntil = nil
        activeUntil = deadline
        timer?.cancel()
        let delay = deadline.timeIntervalSince(now())
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.expireIfNeeded()
        }
    }
}
