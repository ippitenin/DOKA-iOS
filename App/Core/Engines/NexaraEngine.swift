import Foundation

/// Сетевой движок поверх перенесённого из macOS-версии `TranscriptionClient`.
/// Сам клиент не знает ни про Keychain, ни про настройки — ключ и адрес
/// приходят сюда, поэтому файл клиента переехал без единой правки.
@MainActor
final class NexaraEngine: SpeechEngine {
    let id: SpeechEngineID = .nexara

    private let client = TranscriptionClient()
    private let settings = SettingsStore.shared

    var readiness: EngineReadiness {
        guard settings.providerConfig != nil else { return .failed(L("error.notConfigured")) }
        // Keychain читается синхронно; в теле SwiftUI-вью это дорого,
        // поэтому экраны спрашивают готовность по событию, а не на каждый кадр.
        return settings.apiKey == nil ? .needsAPIKey : .ready
    }

    func prepare() async throws {
        guard readiness.isReady else { throw EngineError.notReady(readiness) }
    }

    func transcribe(wavURL: URL, language: String?) async throws -> DictationOutput {
        guard let config = settings.providerConfig else {
            throw EngineError.notReady(.failed(L("error.notConfigured")))
        }
        guard let key = settings.apiKey else {
            throw EngineError.notReady(.needsAPIKey)
        }
        let text = try await client.transcribe(
            fileURL: wavURL,
            language: language,
            apiKey: key,
            config: config
        )
        return DictationOutput(
            text: text,
            detectedLanguage: language,
            modelTag: config.model,
            providerTag: "nexara"
        )
    }

    func release() {}
}
