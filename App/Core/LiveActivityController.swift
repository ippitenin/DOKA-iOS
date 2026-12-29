import ActivityKit
import UIKit

/// Один остров на приложение. Показывает дежурство и диктовку, меняется только
/// вместе с состоянием.
///
/// ЛОВУШКА: из фона iOS даёт начать показ лишь команде (`DictateIntent`).
/// Просьбе клавиатуры она откажет, поэтому остров включается заранее, вместе с
/// дежурством, пока DOKA на экране.
@MainActor
final class LiveActivityController {
    typealias Phase = DictationActivity.Phase

    /// Сколько видно готовый текст.
    static let outcomeTime: TimeInterval = 4

    private var activity: Activity<DictationActivity>?
    private var shown: Phase?
    /// Готовый текст, пока он на экране.
    private var outcome: Phase?
    private var outcomeTask: Task<Void, Never>?
    private var state: DictationController.State = .idle
    private var standbyUntil: Date?
    /// Обновления уходят системе по одному и в том же порядке.
    private var queue: Task<Void, Never>?

    init() {
        // Прошлая жизнь приложения могла оставить свой остров.
        let orphans = Activity<DictationActivity>.activities
        if !orphans.isEmpty { enqueue { for orphan in orphans { await orphan.end(nil, dismissalPolicy: .immediate) } } }
        // DOKA смахнули из списка: система предупреждает её, пока она не спит.
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification,
                                               object: nil, queue: .main) { _ in Self.endBeforeExit() }
    }

    /// Разрешён ли «Эфир активности» в Настройках.
    var isAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func update(state: DictationController.State, standbyUntil: Date?) {
        self.state = state
        self.standbyUntil = standbyUntil
        if state != .idle { clearOutcome() }
        refresh()
    }

    /// Диктовка удалась: текст видно несколько секунд.
    func show(text: String, copied: Bool) {
        outcome = .done(text, copied: copied)
        outcomeTask?.cancel()
        outcomeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.outcomeTime))
            guard !Task.isCancelled else { return }
            self?.outcome = nil
            self?.refresh()
        }
    }

    /// Пока итог на экране, засыпать рано: остров остался бы с ним навсегда.
    func waitForOutcome() async { await outcomeTask?.value }

    /// Что показывать. nil: показывать нечего.
    nonisolated static func phase(state: DictationController.State, standbyUntil: Date?, outcome: Phase?) -> Phase? {
        switch state {
        case .recording(let startedAt): return .recording(since: startedAt)
        case .transcribing: return .transcribing
        case .error(let message): return .failed(message: message)
        case .idle: return outcome ?? standbyUntil.map { .standby(until: $0) }
        }
    }

    private func clearOutcome() {
        outcomeTask?.cancel()
        outcomeTask = nil
        outcome = nil
    }

    private func refresh() {
        #if DEBUG
        if Demo.isOn { return }
        #endif
        show(Self.phase(state: state, standbyUntil: standbyUntil, outcome: outcome))
    }

    func show(_ phase: Phase?) {
        // Остров могли смахнуть, а через восемь часов его убирает сама iOS.
        if let activity, activity.activityState == .ended || activity.activityState == .dismissed {
            self.activity = nil
            shown = nil
        }
        guard phase != shown else { return }
        guard let phase else { return hide() }
        let content = ActivityContent(state: phase, staleDate: phase.staleDate())
        if let activity {
            shown = phase
            enqueue { await activity.update(content) }
        } else {
            guard isAllowed else { return }
            do {
                activity = try Activity.request(attributes: DictationActivity(), content: content)
                shown = phase
                DebugLog.write("остров показан")
            } catch {
                DebugLog.write("остров не показан: \(error as NSError)")
            }
        }
    }

    private func hide() {
        shown = nil
        guard let activity else { return }
        self.activity = nil
        enqueue { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    private func enqueue(_ work: @escaping @Sendable () async -> Void) {
        let previous = queue
        queue = Task {
            await previous?.value
            await work()
        }
    }

    /// Процесс сейчас завершат, поэтому ждём прямо здесь, но недолго.
    private nonisolated static func endBeforeExit() {
        KeyboardShared.shared?.standbyUntil = nil
        KeyboardChannel.post(KeyboardChannel.standbyName)
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            for activity in Activity<DictationActivity>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 2)
    }
}
