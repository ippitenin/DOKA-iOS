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
    /// Отпущенная модель, которую ещё держит идущая расшифровка файла. Вторая
    /// копия рядом с ней заняла бы память и те же ядра.
    private weak var busyRuntime: TinyASRRuntime?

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

    /// Расшифровка файла: слова с временем. Запись читается порциями, память от
    /// её длины не зависит. Диктовка, начатая посреди файла, ждёт один кусок.
    func transcribeFile(wavURL: URL, language: String?,
                        onProgress: @escaping @Sendable (Double) -> Void) async throws -> FileSpeech {
        let choice = TinyASRLanguage.choice(for: language)
        guard choice != .unsupported else {
            throw EngineError.notReady(.unsupported(L("error.tinyasrLanguage")))
        }
        let speech = try await loadedRuntime().transcribeFile(wavURL: wavURL, language: choice, onProgress: onProgress)
        guard !speech.words.isEmpty else { throw EngineError.emptyResult }
        return speech
    }

    /// Идущее распознавание держит `runtime` само и доработает до конца,
    /// память освободится после него.
    func release() {
        runtime = nil
    }

    /// Какая копия модели в работе: двух быть не должно.
    var modelIdentity: ObjectIdentifier? { (runtime ?? busyRuntime).map { ObjectIdentifier($0) } }

    private func loadedRuntime() throws -> TinyASRRuntime {
        if let runtime = runtime ?? busyRuntime {
            self.runtime = runtime
            return runtime
        }
        guard let files = TinyASRFiles.bundled else { throw EngineError.notReady(readiness) }
        let runtime = TinyASRRuntime(files: files)
        self.runtime = runtime
        busyRuntime = runtime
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

/// Что услышали в файле.
struct FileSpeech {
    let words: [TranscriptWord]
    let language: String
}

/// WAV 16 кГц mono порциями.
private final class WavReader {
    private let file: AVAudioFile

    init(url: URL) throws {
        file = try AVAudioFile(forReading: url)
        guard file.processingFormat.sampleRate == Double(WavWriter.sampleRate),
              file.processingFormat.channelCount == 1 else { throw AudioFileDecoder.DecoderError.readFailed }
    }

    var length: Int { Int(file.length) }
    var duration: Double { Double(file.length) / Double(WavWriter.sampleRate) }

    func rewind() { file.framePosition = 0 }

    /// `nil` в конце записи.
    func read(_ count: Int) throws -> [Float]? {
        let count = min(count, Int(file.length - file.framePosition))
        guard count > 0 else { return nil }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(count)) else {
            throw AudioFileDecoder.DecoderError.readFailed
        }
        try file.read(into: buffer, frameCount: AVAudioFrameCount(count))
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else {
            throw AudioFileDecoder.DecoderError.readFailed
        }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }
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

    /// Файл на минуты и часы. После каждого куска очередь свободна, поэтому
    /// диктовка, пришедшая посреди файла, встаёт перед следующим куском.
    func transcribeFile(wavURL: URL, language: TinyASRLanguage.Choice,
                        onProgress: @Sendable (Double) -> Void) async throws -> FileSpeech {
        try Task.checkCancellation()
        let models = try loadedModels()
        let audio = try WavReader(url: wavURL)

        // Первый проход меряет громкость всей записи, второй распознаёт.
        var meter = TinyASRGain.Meter()
        while let samples = try audio.read(Self.languageSamples) {
            meter.add(samples)
            await Task.yield()
            try Task.checkCancellation()
        }
        let gain = TinyASRGain.gain(for: meter.level)

        var code = TinyASRLanguage.fallback
        if case .fixed(let fixed) = language {
            code = fixed
        } else {
            // Запись может начинаться с тишины или музыки: берём первую минуту,
            // в которой нашлась речь.
            audio.rewind()
            while let samples = try audio.read(Self.languageSamples) {
                let raised = TinyASRGain.amplify(samples, by: gain)
                if let found = Self.detectSpeech(raised, models: models) {
                    code = TinyASRLanguage.resolve(detected: found.code, probability: found.probability)
                    break
                }
                await Task.yield()
                try Task.checkCancellation()
            }
        }

        var reason = ErrorBuffer()
        guard let file = tinyasr_file_new(models.recognizer, code, 0, &reason.bytes, reason.bytes.count) else {
            throw reason.error
        }
        defer { tinyasr_file_free(file) }

        var words: [TranscriptWord] = []
        func drain() async throws {
            while let json = tinyasr_file_next(file) {
                TinyASRText.append(piece: String(cString: json), to: &words)
                onProgress(min(1, Double(tinyasr_file_position(file)) / max(audio.duration, 0.01)))
                await Task.yield()
                try Task.checkCancellation()
            }
        }
        audio.rewind()
        while let samples = try audio.read(Self.chunkSamples) {
            let raised = TinyASRGain.amplify(samples, by: gain)
            raised.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
            try await drain()
        }
        tinyasr_file_finish(file)
        try await drain()
        return FileSpeech(words: words, language: code)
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
        let found = detectSpeech(samples, models: models)
        return TinyASRLanguage.resolve(detected: found?.code, probability: found?.probability ?? 0)
    }

    /// `nil`, если речи в записи не нашлось.
    private static func detectSpeech(_ samples: [Float], models: Models) -> (code: String, probability: Float)? {
        var code = [CChar](repeating: 0, count: 32)
        var probability: Float = 0
        let found = tinylid_detect(models.languageDetector, samples, min(samples.count, languageSamples),
                                   TinyASRLanguage.supported.joined(separator: ","),
                                   &code, code.count, &probability)
        return found == 1 ? (String(cString: code), probability) : nil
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
        let reader = try WavReader(url: url)
        return try reader.read(reader.length) ?? []
    }

    /// Буфер, в который библиотека пишет причину отказа.
    private struct ErrorBuffer {
        var bytes = [CChar](repeating: 0, count: 512)

        var error: EngineError {
            systemLog("tinyasr отказал: %@", String(cString: bytes))
            return .notReady(.failed(L("error.engineNotReady")))
        }
    }
}
