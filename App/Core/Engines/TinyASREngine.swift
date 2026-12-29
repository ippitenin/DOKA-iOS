import AVFoundation
import CTinyASR
import Foundation

/// tinyasr (Telegram, GPL-3.0): русский, английский и украинский на
/// устройстве. Модель лежит внутри приложения, поэтому качать нечего.
///
/// Считает на процессоре. Для DOKA это главное: распознавание по просьбе
/// клавиатуры идёт в фоне, а видеоядро iOS фоновым приложениям не даёт.
/// Импорт `CTinyASR` заперт в этом файле.
@MainActor
final class TinyASREngine: SpeechEngine {
    let id: SpeechEngineID = .tinyASR
    /// У библиотеки свой детектор речи, а наша обрезка по громкости
    /// выбрасывает шёпот и начала коротких фраз.
    let wantsSilenceRemoval = false

    private var runtime: TinyASRRuntime?

    var readiness: EngineReadiness {
        TinyASRFiles.bundled == nil ? .failed(L("error.engineNotReady")) : .ready
    }

    func prepare() async throws {
        try await loadedRuntime().load()
    }

    func transcribe(wavURL: URL, language: String?) async throws -> DictationOutput {
        let choice = TinyASRLanguage.choice(for: language)
        guard choice != .unsupported else {
            throw EngineError.notReady(.unsupported(L("error.tinyasrLanguage")))
        }
        let result = try await loadedRuntime().transcribe(wavURL: wavURL, language: choice)
        guard !result.text.isEmpty else { throw EngineError.emptyResult }
        return DictationOutput(text: result.text, detectedLanguage: result.language,
                               modelTag: "tinyasr-en-ru-uk", providerTag: "tinyasr")
    }

    /// Идущее распознавание держит `runtime` само и доработает до конца,
    /// память освободится после него.
    func release() {
        runtime = nil
    }

    private func loadedRuntime() throws -> TinyASRRuntime {
        if let runtime { return runtime }
        guard let files = TinyASRFiles.bundled else { throw EngineError.notReady(readiness) }
        let runtime = TinyASRRuntime(files: files)
        self.runtime = runtime
        return runtime
    }
}

/// Файлы модели внутри приложения (кладёт `scripts/tinyasr.sh`).
private struct TinyASRFiles: Sendable {
    let recognizer: URL
    let voiceDetector: URL
    let languageDetector: URL

    static let bundled: TinyASRFiles? = {
        let bundle = Bundle.main
        guard let recognizer = bundle.url(forResource: "en-ru-uk", withExtension: "tzf"),
              let voice = bundle.url(forResource: "silero_vad", withExtension: "onnx"),
              let language = bundle.url(forResource: "tinylid", withExtension: "bin") else { return nil }
        return TinyASRFiles(recognizer: recognizer, voiceDetector: voice, languageDetector: language)
    }()
}

/// Загруженная модель. Свой последовательный исполнитель: распознавание —
/// синхронный счёт, в кооперативном пуле он занимал бы чужой поток. Высокий
/// приоритет очереди держит счёт на быстрых ядрах.
private actor TinyASRRuntime {
    private let queue = DispatchSerialQueue(label: "com.pitenin.doka.tinyasr", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Владелец памяти библиотеки: освобождает её вместе с собой.
    private final class Models {
        let recognizer: OpaquePointer
        let languageDetector: OpaquePointer

        init(recognizer: OpaquePointer, languageDetector: OpaquePointer) {
            self.recognizer = recognizer
            self.languageDetector = languageDetector
        }

        deinit {
            tinyasr_free(recognizer)
            tinylid_free(languageDetector)
        }
    }

    private let files: TinyASRFiles
    private var models: Models?

    /// Порция записи между проверками отмены.
    private static let chunkSamples = 5 * WavWriter.sampleRate
    /// Определителю языка хватает начала записи.
    private static let languageSamples = 60 * WavWriter.sampleRate

    init(files: TinyASRFiles) {
        self.files = files
    }

    func load() throws {
        _ = try loadedModels()
    }

    func transcribe(wavURL: URL, language: TinyASRLanguage.Choice) throws -> (text: String, language: String) {
        try Task.checkCancellation()
        let models = try loadedModels()
        let recorded = try Self.samples(of: wavURL)
        DebugLog.write(String(format: "уровень записи %.0f дБ", TinyASRGain.level(of: recorded)))
        let samples = TinyASRGain.apply(to: recorded)
        let code: String
        switch language {
        case .fixed(let fixed): code = fixed
        case .detect, .unsupported: code = Self.detect(samples, models: models)
        }

        var reason = ErrorBuffer()
        // beam 0 — ширина поиска по умолчанию, с ней и сняты замеры.
        guard let file = tinyasr_file_new(models.recognizer, code, 0, &reason.bytes, reason.bytes.count) else {
            throw reason.error
        }
        defer { tinyasr_file_free(file) }

        var pieces: [String] = []
        func drain() throws {
            while let json = tinyasr_file_next(file) {
                let piece = TinyASRText.text(fromPiece: String(cString: json))
                if !piece.isEmpty { pieces.append(piece) }
                try Task.checkCancellation()
            }
        }
        for start in stride(from: 0, to: samples.count, by: Self.chunkSamples) {
            try Task.checkCancellation()
            let count = min(Self.chunkSamples, samples.count - start)
            samples.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress! + start, count) }
            try drain()
        }
        tinyasr_file_finish(file)
        try drain()
        return (pieces.joined(separator: " "), code)
    }

    private func loadedModels() throws -> Models {
        if let models { return models }
        var reason = ErrorBuffer()
        guard let recognizer = tinyasr_load_file(files.recognizer.path, files.voiceDetector.path,
                                                 &reason.bytes, reason.bytes.count) else { throw reason.error }
        let threads = Self.performanceCores
        tinyasr_set_threads(recognizer, threads)

        let language = try Data(contentsOf: files.languageDetector)
        let voice = try Data(contentsOf: files.voiceDetector)
        guard let detector = language.withUnsafeBytes({
            tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, $0.count)
        }) else {
            tinyasr_free(recognizer)
            throw EngineError.notReady(.failed(L("error.engineNotReady")))
        }
        _ = voice.withUnsafeBytes { tinylid_set_vad(detector, $0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
        tinylid_set_threads(detector, threads)

        let loaded = Models(recognizer: recognizer, languageDetector: detector)
        models = loaded
        return loaded
    }

    private static func detect(_ samples: [Float], models: Models) -> String {
        var code = [CChar](repeating: 0, count: 32)
        var probability: Float = 0
        let found = tinylid_detect(models.languageDetector, samples, min(samples.count, languageSamples),
                                   TinyASRLanguage.supported.joined(separator: ","),
                                   &code, code.count, &probability)
        return TinyASRLanguage.resolve(detected: found == 1 ? String(cString: code) : nil, probability: probability)
    }

    /// Быстрые ядра. Делить работу ещё и с медленными, по замерам авторов,
    /// невыгодно: шаг ждёт самую долгую часть.
    private static let performanceCores: UInt32 = {
        var count: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, nil, 0) == 0, count > 0 else { return 2 }
        return UInt32(min(count, 4))
    }()

    /// WAV 16 кГц mono целиком: диктовка — секунды и минуты.
    private static func samples(of url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard file.processingFormat.sampleRate == Double(WavWriter.sampleRate),
              file.processingFormat.channelCount == 1 else { throw AudioFileDecoder.DecoderError.readFailed }
        guard file.length > 0 else { return [] }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(file.length)) else {
            throw AudioFileDecoder.DecoderError.readFailed
        }
        try file.read(into: buffer)
        guard let channel = buffer.floatChannelData?[0] else { throw AudioFileDecoder.DecoderError.readFailed }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }

    /// Буфер, в который библиотека пишет причину отказа.
    private struct ErrorBuffer {
        var bytes = [CChar](repeating: 0, count: 512)

        var error: EngineError {
            NSLog("DOKA: tinyasr отказал: %@", String(cString: bytes))
            return .notReady(.failed(L("error.engineNotReady")))
        }
    }
}
