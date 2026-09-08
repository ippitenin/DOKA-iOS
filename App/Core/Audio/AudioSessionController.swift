import AVFoundation
import Foundation

/// Аудиосессия iOS — то, чего на macOS нет вовсе.
///
/// Главная ловушка портирования: сессию нужно активировать СТРОГО до того, как
/// читается формат входа и стартует AVAudioEngine. Иначе `inputFormat.sampleRate`
/// приходит нулевым и запись падает с «нет устройства ввода».
///
/// Режим «дежурства» (`keepAlive`) держит сессию между диктовками: без него
/// процесс приложения засыпает в фоне и перестаёт слышать просьбы клавиатуры,
/// а разбудить его оттуда нечем — `openURL` из расширения на iOS 26 не работает
/// (проверено спайком, см. spike/RESULTS.md).
final class AudioSessionController {
    static let shared = AudioSessionController()

    /// Прерывание: звонок, будильник, другое приложение забрало вход.
    var onInterrupted: (() -> Void)?
    /// Пропал маршрут: выдернули наушники, отвалился Bluetooth.
    var onRouteLost: (() -> Void)?
    /// Аудиослужбы перезапустились — движок и сессия невалидны, всё пересоздавать.
    var onMediaServicesReset: (() -> Void)?

    private let session = AVAudioSession.sharedInstance()
    private var observing = false
    private(set) var keepAlive = false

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
        try session.setPreferredSampleRate(48_000)
        try session.setPreferredIOBufferDuration(0.02)   // ~1024 кадра, как у тапа
        try session.setActive(true)
    }

    /// Отпускает сессию, если не включён режим дежурства.
    func deactivateIfPossible() {
        guard !keepAlive else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Режим дежурства: приложение остаётся живым в фоне и слышит клавиатуру.
    func setKeepAlive(_ enabled: Bool) throws {
        keepAlive = enabled
        if enabled {
            try activateForRecording()
        } else {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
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
            if type == .began { self?.onInterrupted?() }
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
