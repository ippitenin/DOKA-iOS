import Foundation

/// Сетевой движок, распознаёт сервис Nexara.
@MainActor
final class NexaraEngine: SpeechEngine {
    let id: SpeechEngineID = .nexara

    /// Связка ключей читается синхронно, поэтому экраны спрашивают готовность по
    /// событию (`ActiveEngine`).
    var readiness: EngineReadiness { Nexara.apiKey == nil ? .needsAPIKey : .ready }

    func prepare() async throws {
        guard readiness.isReady else { throw EngineError.notReady(readiness) }
    }

    func transcribe(wavURL: URL, language: String?) async throws -> DictationOutput {
        guard let key = Nexara.apiKey else { throw EngineError.notReady(.needsAPIKey) }
        let text = try await NexaraClient(apiKey: key).transcribe(wavURL: wavURL, language: language)
        return DictationOutput(text: text, detectedLanguage: language, modelTag: Nexara.model, providerTag: "nexara")
    }

    func release() {}
}
