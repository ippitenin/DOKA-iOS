import AVFoundation
import Foundation

/// Откуда запись берёт звук: микрофон, а в сквозных тестах файл с голосом.
@MainActor
protocol SoundSource: AnyObject {
    /// Разрешил ли человек микрофон.
    var isAllowed: Bool { get }
    var isRunning: Bool { get }
    /// Звук пропал или сменился вход: запись, если шла, надо завершать.
    var onChange: (() -> Void)? { get set }
    /// Включает звук и отвечает его форматом. `onBuffer` зовётся на звуковом
    /// потоке.
    func start(for use: AudioSessionController.Use, onBuffer: @escaping @Sendable (CapturedBuffer) -> Void) throws -> AVAudioFormat
    /// Запись открыта: с этого мгновения звук кому-то нужен.
    func recordingBegan()
    func stop()
}

/// Буфер, который после отправки никто, кроме получателя, не трогает. Сам тип
/// `Sendable` не объявлен.
struct CapturedBuffer: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
}

/// Микрофон телефона.
@MainActor
final class Microphone: SoundSource {
    var onChange: (() -> Void)?
    private var engine: AVAudioEngine?
    private var configObserver: NSObjectProtocol?

    var isAllowed: Bool { AVAudioApplication.shared.recordPermission == .granted }
    var isRunning: Bool { engine?.isRunning == true }

    func start(for use: AudioSessionController.Use, onBuffer: @escaping @Sendable (CapturedBuffer) -> Void) throws -> AVAudioFormat {
        stop()
        // Сессия строго раньше движка: иначе частота входа приходит нулевой.
        try AudioSessionController.shared.activate(for: use)
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw AudioRecorder.RecorderError.noInputDevice
        }
        Self.installTap(on: input, format: format, onBuffer: onBuffer)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw AudioRecorder.RecorderError.engineStartFailed(error)
        }
        self.engine = engine

        AudioSessionController.shared.onInputLost = { [weak self] in self?.onChange?() }
        // Смена или пропажа устройства: подключили AirPods и тому подобное.
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange?() }
        }
        return format
    }

    func recordingBegan() {}

    func stop() {
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
            self.configObserver = nil
        }
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        AudioSessionController.shared.onInputLost = nil
    }

    /// Блок зовётся на звуковом потоке, поэтому собран вне главного актора.
    private nonisolated static func installTap(on input: AVAudioInputNode, format: AVAudioFormat,
                                               onBuffer: @escaping @Sendable (CapturedBuffer) -> Void) {
        // 1024 кадра это около 21 мс при 48 кГц: панели получают уровень 47 раз
        // в секунду. На 4096 реакция на голос заметно запаздывала.
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            onBuffer(CapturedBuffer(buffer: buffer))
        }
    }
}

#if DEBUG
/// Голос из файла вместо микрофона. Сквозные тесты проходят с ним настоящий
/// путь диктовки там, где говорить некому: запись, распознавание, словарь,
/// историю и буфер обмена. Включается переменной `DOKA_VOICE`.
@MainActor
final class VoiceFile: SoundSource {
    nonisolated(unsafe) static var url = ProcessInfo.processInfo.environment["DOKA_VOICE"].map(URL.init(fileURLWithPath:))
    /// Во сколько раз быстрее настоящей речи.
    static var speed = 1.0
    /// Фраза отдана записи целиком, и после неё немного тишины. По часам об этом
    /// судить нельзя: на занятом процессоре таймер пропускает такты.
    static var isSpoken: Bool { current?.feeder?.isSpoken == true }
    private static weak var current: VoiceFile?

    var onChange: (() -> Void)?
    let isAllowed = true
    var isRunning: Bool { feeder != nil }
    private var feeder: Feeder?

    func start(for use: AudioSessionController.Use, onBuffer: @escaping @Sendable (CapturedBuffer) -> Void) throws -> AVAudioFormat {
        stop()
        guard let url = Self.url else { throw AudioRecorder.RecorderError.noInputDevice }
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard let voice = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw AudioRecorder.RecorderError.noInputDevice
        }
        try file.read(into: voice)
        feeder = Feeder(voice: voice, speed: Self.speed, onBuffer: onBuffer)
        Self.current = self
        return format
    }

    /// На дежурстве звук идёт давно, а фраза должна начаться вместе с записью.
    func recordingBegan() { feeder?.rewind() }

    func stop() {
        feeder?.stop()
        feeder = nil
    }

    /// Отдаёт файл порциями по 20 мс, как микрофон, а после конца тишину.
    private final class Feeder: @unchecked Sendable {
        private let queue = DispatchQueue(label: "com.pitenin.doka.voice")
        private let timer: DispatchSourceTimer
        private let voice: AVAudioPCMBuffer
        private var position = 0

        init(voice: AVAudioPCMBuffer, speed: Double, onBuffer: @escaping @Sendable (CapturedBuffer) -> Void) {
            self.voice = voice
            timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: 0.02 / speed)
            timer.setEventHandler { [weak self] in
                guard let self, let portion = self.next() else { return }
                onBuffer(CapturedBuffer(buffer: portion))
            }
            timer.resume()
        }

        var isSpoken: Bool {
            queue.sync { position >= Int(voice.frameLength) + Int(voice.format.sampleRate / 2) }
        }

        func rewind() { queue.sync { position = 0 } }
        func stop() { timer.cancel() }

        private func next() -> AVAudioPCMBuffer? {
            let count = Int(voice.format.sampleRate * 0.02)
            guard let portion = AVAudioPCMBuffer(pcmFormat: voice.format, frameCapacity: AVAudioFrameCount(count)),
                  let target = portion.floatChannelData?[0], let source = voice.floatChannelData?[0] else { return nil }
            portion.frameLength = AVAudioFrameCount(count)
            for index in 0..<count {
                let frame = position + index
                target[index] = frame < Int(voice.frameLength) ? source[frame] : 0
            }
            position += count
            return portion
        }
    }
}
#endif
