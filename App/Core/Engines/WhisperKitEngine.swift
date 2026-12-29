import Foundation
import WhisperKit

/// Whisper на устройстве через WhisperKit (CoreML: ANE/GPU/CPU).
/// Импорт WhisperKit намеренно заперт в этом файле — у пакета свои
/// `TranscriptionResult`/`TranscriptionSegment`, не путать с типами DOKA.
@MainActor
final class WhisperKitEngine: SpeechEngine {
    let id: SpeechEngineID = .whisperKit

    private var whisperKit: WhisperKit?
    /// Идущая загрузка: диктовка, начатая посреди неё, ждёт ту же модель, вторая
    /// копия на полтора гигабайта в память не поместилась бы.
    private var loading: Task<WhisperKit, Error>?
    private let store = WhisperModelStore.shared

    var readiness: EngineReadiness {
        #if targetEnvironment(simulator)
        // Скачать модель симулятор даёт, а прочитать её CoreML не может:
        // веса скомпилированы под устройство. Честно говорим это заранее,
        // а не после долгой загрузки.
        return .unsupported(L("error.localEngineSimulator"))
        #else
        switch store.state {
        case .notDownloaded: return .needsDownload
        case .downloading(let progress): return .downloading(progress)
        case .failed(let message): return .failed(message)
        case .ready: return .ready
        }
        #endif
    }

    var needsConsentToDownload: Bool { !WhisperModelStore.modelExists }

    func prepare() async throws {
        if !WhisperModelStore.modelExists { await store.download() }
        guard WhisperModelStore.modelExists else { throw EngineError.notReady(readiness) }
        guard whisperKit == nil else { return }
        #if targetEnvironment(simulator)
        // Модели WhisperKit скомпилированы под устройство: в симуляторе
        // CoreML отказывается их читать («Error in reading the MIL network»).
        // Сообщаем честно, вместо невнятной системной ошибки.
        throw EngineError.notReady(.unsupported(L("error.localEngineSimulator")))
        #else
        // Первая компиляция CoreML под конкретный чип занимает минуты —
        // поэтому загрузка идёт заранее, а не в момент первой диктовки.
        let config = WhisperKitConfig(
            model: WhisperModelStore.variant,
            downloadBase: WhisperModelStore.base,
            modelFolder: WhisperModelStore.modelFolder.path,
            verbose: false,
            logLevel: .error,
            prewarm: true,
            load: true,
            download: false
        )
        let task = loading ?? Task { try await WhisperKit(config) }
        loading = task
        do {
            let model = try await task.value
            // Пока грузилась, её могли отпустить: в память она уже не нужна.
            if loading == task { whisperKit = model }
        } catch {
            if loading == task { loading = nil }
            throw error
        }
        if loading == task { loading = nil }
        guard whisperKit != nil else { throw CancellationError() }
        #endif
    }

    func transcribe(wavURL: URL, language: String?) async throws -> DictationOutput {
        if whisperKit == nil { try await prepare() }
        guard let whisperKit else { throw EngineError.notReady(readiness) }

        let options = DecodingOptions(
            task: .transcribe,
            language: language,          // nil — автоопределение
            skipSpecialTokens: true,
            wordTimestamps: false,       // диктовке пословные тайм-коды не нужны
            chunkingStrategy: .vad
        )
        // Возврат false из колбэка просит декодер остановиться: отмена
        // не ждёт конца инференса.
        let results = try await whisperKit.transcribe(
            audioPath: wavURL.path,
            decodeOptions: options,
            callback: { _ in Task.isCancelled ? false : nil }
        )
        try Task.checkCancellation()

        let text = results.map(\.text)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw EngineError.emptyResult }

        return DictationOutput(
            text: text,
            detectedLanguage: results.first?.language,
            modelTag: WhisperModelStore.variant,
            engine: id
        )
    }

    func release() {
        whisperKit = nil   // модель держит порядка гигабайта — отпускаем сразу
        loading = nil
    }
}
