import AVFoundation
import Foundation

/// Запись с микрофона: AVAudioEngine tap → AVAudioConverter → 16 кГц mono Int16 WAV.
///
/// Tap-колбэк приходит на внутреннем потоке AVAudioEngine, а start/stop/cancel —
/// с главного. Всё состояние сессии (конвертер, writer, уровень) живёт в Session
/// и доступно ТОЛЬКО на последовательной очереди `queue` — это устраняет гонку
/// между дозаписью хвостовых буферов и финализацией файла.
///
/// Движок живёт в двух режимах. Обычный: включён только на время записи.
/// Дежурство: включён постоянно, а звук без открытой `Session` сразу
/// отбрасывается — ни на диск, ни в память он не попадает.
@MainActor
final class AudioRecorder: StandbyMicrophone {
    enum RecorderError: LocalizedError {
        case noInputDevice
        case engineStartFailed(Error)

        var errorDescription: String? {
            switch self {
            case .noInputDevice: return L("error.noInputDevice")
            case .engineStartFailed: return L("error.recordingStartFailed")
            }
        }
    }

    /// Колбэки вызываются на главном потоке.
    var onLevel: ((Float) -> Void)?
    /// Человек замолчал. Зовётся один раз и только для записи, которую об этом
    /// просили.
    var onPause: (() -> Void)?
    /// Вход пропал или сменился: запись, если шла, надо завершать.
    var onConfigurationChange: (() -> Void)?

    private let queue = DispatchQueue(label: "com.pitenin.doka.audio")
    private var engine: AVAudioEngine?
    private var inputFormat: AVAudioFormat?
    private var configObserver: NSObjectProtocol?
    private var standby = false

    /// Порог логарифмического уровня (0…1), выше которого буфер считается «речью».
    /// Тишина/фоновый шум (~−50…−40 дБ) даёт уровень ниже, реальный голос — выше.
    /// Нужен для оценки активного времени речи без пауз (статистика дашборда).
    ///
    /// ВАЖНО: порог живёт на СТАРОЙ dB-кривой (`speechLevel`) и не должен ехать
    /// вслед за кривой для UI — иначе поедут «Скорость речи», сэкономленное время
    /// и множитель на дашборде, которые считаются от накопленного `speechTime`.
    private nonisolated static let speechLevelThreshold: Float = 0.2

    /// Кривая уровня для панелей записи. Логарифмическая шкала (dB) сжимает
    /// обычную речь в узкий диапазон и выглядит вяло, поэтому уровень строится
    /// по линейным RMS и пику с узкими рабочими окнами: чуть выше шума — уже
    /// заметное движение, гамма поднимает тихую речь.
    private nonisolated enum Level {
        static let rmsFloor: Float = 0.009
        static let rmsRange: Float = 0.018
        static let peakFloor: Float = 0.024
        static let peakRange: Float = 0.07
        static let peakWeight: Float = 0.75
        static let gamma: Float = 0.72
        /// Подъём быстрый, спад медленный: голос должен «выстреливать» сразу,
        /// а затухать плавно, иначе панель дёргается на паузах между словами.
        static let attack: Float = 0.5
        static let release: Float = 0.18

        static func normalize(rms: Float, peak: Float) -> Float {
            let rmsLevel = max(0, min(1, (rms - rmsFloor) / rmsRange))
            let peakLevel = max(0, min(1, (peak - peakFloor) / peakRange))
            return pow(max(rmsLevel, peakLevel * peakWeight), gamma)
        }
    }

    /// Состояние одной сессии записи. Доступ только на `queue`.
    private final class Session: @unchecked Sendable {
        let converter: AVAudioConverter
        let writer: WavWriter
        let targetFormat: AVAudioFormat
        var smoothedLevel: Float = 0
        /// Накопленное время, когда реально звучал голос (сек), без тишины и пауз.
        var speechTime: TimeInterval = 0
        var finished = false
        /// nil: конца паузы не ждём.
        var pause: PauseDetector?

        init(converter: AVAudioConverter, writer: WavWriter, targetFormat: AVAudioFormat, pause: PauseDetector?) {
            self.converter = converter
            self.writer = writer
            self.targetFormat = targetFormat
            self.pause = pause
        }
    }

    /// Доступ только на `queue`.
    private nonisolated(unsafe) var session: Session?

    private(set) var isRecording = false
    var isStandbyRunning: Bool { standby && engine?.isRunning == true }

    /// Имя текущего входа — для метаданных истории. Best-effort: может быть nil.
    var currentInputDeviceName: String? {
        AVAudioSession.sharedInstance().currentRoute.inputs.first?.portName
    }

    // MARK: - Дежурство

    func startStandby() throws {
        guard AVAudioApplication.shared.recordPermission == .granted else {
            throw RecorderError.noInputDevice
        }
        teardownEngine()
        do {
            try AudioSessionController.shared.activateForStandby()
            try startEngine()
            standby = true
        } catch {
            stopStandby()
            throw error
        }
    }

    func stopStandby() {
        standby = false
        // Идущую запись не рвём: движок остановит её `stop()`.
        if !isRecording { teardownEngine() }
        AudioSessionController.shared.releaseStandby()
    }

    // MARK: - Запись

    /// Стартует запись во временный WAV-файл, возвращает его URL.
    /// `stopsOnPause`: сообщить через `onPause`, когда человек замолчит.
    func start(stopsOnPause: Bool = false) throws -> URL {
        discardSession()
        // На дежурстве движок уже работает. Заново его не поднимаем: диктовку
        // просит клавиатура, а из фона iOS включить микрофон не даст.
        if !isStandbyRunning {
            teardownEngine()
            try AudioSessionController.shared.activateForRecording()
            try startEngine()
        }
        guard let inputFormat else { throw RecorderError.noInputDevice }
        let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: true
        )!
        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw RecorderError.noInputDevice
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("doka-\(UUID().uuidString).wav")
        let newSession = Session(converter: converter, writer: try WavWriter(url: url), targetFormat: targetFormat,
                                 pause: stopsOnPause ? PauseDetector() : nil)
        queue.sync { session = newSession }
        isRecording = true
        return url
    }

    private func startEngine() throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw RecorderError.noInputDevice
        }

        installTap(on: input, format: format)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw RecorderError.engineStartFailed(error)
        }
        self.engine = engine
        inputFormat = format

        AudioSessionController.shared.onInterrupted = { [weak self] in
            self?.onConfigurationChange?()
        }
        AudioSessionController.shared.onRouteLost = { [weak self] in
            self?.onConfigurationChange?()
        }

        // Смена/пропажа аудиоустройства (подключили AirPods и т.п.).
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onConfigurationChange?() }
        }
    }

    /// Блок зовётся на звуковом потоке, поэтому собран вне главного актора.
    private nonisolated func installTap(on input: AVAudioInputNode, format: AVAudioFormat) {
        // 1024 кадра — ~21 мс при 48 кГц: панели получают уровень ~47 раз в секунду.
        // На 4096 (~85 мс) реакция на голос заметно запаздывала.
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            let captured = CapturedBuffer(buffer: buffer)
            self?.queue.async {
                guard let self, let session = self.session else { return }
                self.process(buffer: captured.buffer, in: session)
            }
        }
    }

    /// Буфер после блока никто, кроме `queue`, не трогает, а сам тип
    /// `Sendable` не объявлен.
    private struct CapturedBuffer: @unchecked Sendable {
        let buffer: AVAudioPCMBuffer
    }

    /// Останавливает запись, дожимает хвост конвертера и финализирует WAV.
    /// `speechDuration` — время активной речи (сек) без тишины и пауз.
    func stop() -> (url: URL, duration: TimeInterval, speechDuration: TimeInterval)? {
        isRecording = false
        if !standby { teardownEngine() }
        var result: (url: URL, duration: TimeInterval, speechDuration: TimeInterval)?
        queue.sync {
            guard let s = session, !s.finished else {
                session = nil
                return
            }
            s.finished = true
            drain(s)
            let duration = s.writer.duration
            let speechDuration = s.speechTime
            do {
                try s.writer.finalize()
                result = (s.writer.url, duration, speechDuration)
            } catch {
                NSLog("DOKA: ошибка финализации WAV: \(error.localizedDescription)")
                s.writer.cancelAndDelete()
            }
            session = nil
        }
        return result
    }

    /// Отмена: остановить и удалить файл.
    func cancelAndDelete() {
        isRecording = false
        if !standby { teardownEngine() }
        discardSession()
    }

    private func teardownEngine() {
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
            self.configObserver = nil
        }
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        inputFormat = nil
        AudioSessionController.shared.onInterrupted = nil
        AudioSessionController.shared.onRouteLost = nil
    }

    private func discardSession() {
        queue.sync {
            session?.finished = true
            session?.writer.cancelAndDelete()
            session = nil
        }
    }

    // Выполняется на queue.
    private nonisolated func process(buffer: AVAudioPCMBuffer, in session: Session) {
        guard !session.finished else { return }

        // Уровень: RMS и пик по первому каналу исходного float-буфера.
        if let channel = buffer.floatChannelData?[0] {
            let frames = Int(buffer.frameLength)
            if frames > 0 {
                var sum: Float = 0
                var peak: Float = 0
                for i in 0..<frames {
                    let sample = channel[i]
                    sum += sample * sample
                    peak = max(peak, abs(sample))
                }
                let rms = sqrt(sum / Float(frames))

                // Статистика речи считается по прежней dB-кривой: её порог
                // калиброван под неё, а lifetime-агрегаты дашборда — под порог.
                let db = 20 * log10(max(rms, 1e-7))
                let speechLevel = max(0, min(1, (db + 50) / 50))
                if speechLevel >= Self.speechLevelThreshold {
                    session.speechTime += Double(frames) / buffer.format.sampleRate
                }
                if session.pause?.add(decibels: db, duration: Double(frames) / buffer.format.sampleRate) == true {
                    session.pause = nil
                    DispatchQueue.main.async { [weak self] in self?.onPause?() }
                }

                // Уровень для панелей — своя кривая с быстрым подъёмом.
                let target = Level.normalize(rms: rms, peak: peak)
                let response = target > session.smoothedLevel ? Level.attack : Level.release
                session.smoothedLevel += (target - session.smoothedLevel) * response
                let level = session.smoothedLevel
                DispatchQueue.main.async { [weak self] in
                    self?.onLevel?(level)
                }
            }
        }

        // Ресемплинг в 16 кГц mono Int16.
        let ratio = session.targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: session.targetFormat, frameCapacity: capacity) else { return }

        // Конвертер зовёт блок сразу же, на этом потоке, хотя в SDK он `@Sendable`.
        let captured = CapturedBuffer(buffer: buffer)
        var consumed = false
        var convError: NSError?
        let status = session.converter.convert(to: outBuffer, error: &convError) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return captured.buffer
        }
        guard status != .error, convError == nil else { return }
        append(outBuffer, to: session)
    }

    // Выполняется на queue: дожимает остаток сэмплов из конвертера.
    private nonisolated func drain(_ session: Session) {
        for _ in 0..<8 {
            guard let outBuffer = AVAudioPCMBuffer(pcmFormat: session.targetFormat, frameCapacity: 4096) else { return }
            var convError: NSError?
            let status = session.converter.convert(to: outBuffer, error: &convError) { _, outStatus in
                outStatus.pointee = .endOfStream
                return nil
            }
            append(outBuffer, to: session)
            if status != .haveData || outBuffer.frameLength == 0 { return }
        }
    }

    private nonisolated func append(_ buffer: AVAudioPCMBuffer, to session: Session) {
        guard buffer.frameLength > 0, let samples = buffer.int16ChannelData?[0] else { return }
        let byteCount = Int(buffer.frameLength) * MemoryLayout<Int16>.size
        session.writer.append(Data(bytes: samples, count: byteCount))
    }
}
