import AVFoundation
import Foundation

/// Аудиосессия iOS — то, чего на macOS нет вовсе.
///
/// Главная ловушка портирования: сессию нужно активировать СТРОГО до того, как
/// читается формат входа и стартует AVAudioEngine. Иначе `inputFormat.sampleRate`
/// приходит нулевым и запись падает с «нет устройства ввода».
///
/// Дежурство (`StandbyController`) держит сессию и микрофон между диктовками:
/// без этого процесс засыпает в фоне и перестаёт слышать просьбы клавиатуры,
/// а разбудить его оттуда нечем — `openURL` из расширения на iOS 26 не работает
/// (проверено, подробности в CLAUDE.md).
final class AudioSessionController {
    static let shared = AudioSessionController()

    /// Прерывание: звонок, будильник, другое приложение забрало вход.
    var onInterrupted: (() -> Void)?
    /// Пропал маршрут: выдернули наушники, отвалился Bluetooth.
    var onRouteLost: (() -> Void)?
    /// Прерывание закончилось: микрофон снова можно попросить.
    var onInterruptionEnded: (() -> Void)?
    /// Аудиослужбы перезапустились — движок и сессия невалидны, всё пересоздавать.
    var onMediaServicesReset: (() -> Void)?

    private let session = AVAudioSession.sharedInstance()
    private var observing = false
    /// Сессией владеет дежурство: между диктовками её не отпускаем.
    private var heldByStandby = false

    private init() {}

    var currentInputName: String? {
        session.currentRoute.inputs.first?.portName
    }

    /// Есть ли вообще вход: во время звонка микрофон недоступен.
    var isInputAvailable: Bool { session.isInputAvailable }

    func activateForRecording() throws {
        startObservingIfNeeded()
        // .measurement — сырой сигнал без автоусиления: распознаванию так лучше.
        try session.setCategory(
            .playAndRecord,
            mode: .measurement,
            options: [.allowBluetoothHFP, .defaultToSpeaker, .duckOthers]
        )
        allowHaptics()
        try session.setPreferredSampleRate(48_000)
        try session.setPreferredIOBufferDuration(0.02)   // ~1024 кадра, как у тапа
        try session.setActive(true)
    }

    /// Сессия дежурства. В отличие от диктовки, она живёт часами, поэтому чужую
    /// музыку не приглушает и не переводит наушники в телефонный режим: пишем
    /// с микрофона телефона, звук остаётся в наушниках.
    func activateForStandby() throws {
        startObservingIfNeeded()
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.mixWithOthers, .allowBluetoothA2DP, .defaultToSpeaker]
        )
        allowHaptics()
        try session.setActive(true)
        heldByStandby = true
    }

    /// Прослушивание записи. На дежурстве сессия уже умеет играть, менять её
    /// нельзя: слетел бы микрофон клавиатуры.
    func activateForPlayback() {
        guard !heldByStandby else { return }
        do {
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
        } catch {
            DebugLog.write("звук записи не включился: \(error as NSError)")
        }
    }

    /// При включённом микрофоне iOS глушит вибрацию и сигналы приложения, а на
    /// дежурстве он включён всегда. Настройка слетает вместе с категорией,
    /// поэтому ставится сразу после неё.
    private func allowHaptics() {
        do { try session.setAllowHapticsAndSystemSoundsDuringRecording(true) } catch {
            DebugLog.write("отдачу при записи не разрешили: \(error as NSError)")
        }
    }

    /// Отпускает сессию, если её не держит дежурство.
    func deactivateIfPossible() {
        guard !heldByStandby else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    func releaseStandby() {
        heldByStandby = false
        deactivateIfPossible()
    }

    private func startObservingIfNeeded() {
        guard !observing else { return }
        observing = true
        let center = NotificationCenter.default

        center.addObserver(forName: AVAudioSession.interruptionNotification,
                           object: session, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            // На .began система уже остановила движок. Для диктовки правильно
            // не «продолжать», а завершить запись тем, что успели записать.
            if type == .began { self?.onInterrupted?() } else { self?.onInterruptionEnded?() }
        }

        center.addObserver(forName: AVAudioSession.routeChangeNotification,
                           object: session, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            switch reason {
            case .oldDeviceUnavailable, .routeConfigurationChange, .newDeviceAvailable:
                self?.onRouteLost?()
            default:
                break
            }
        }

        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                           object: session, queue: .main) { [weak self] _ in
            self?.onMediaServicesReset?()
        }
    }
}
