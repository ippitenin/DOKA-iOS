#if DEBUG
import AVFoundation
import Foundation

/// Проверка тракта распознавания без микрофона: синтезируем речь системным
/// голосом, прогоняем её через активный движок и смотрим, что вернулось.
///
/// Нужна потому, что симулятор берёт звук с микрофона Mac, и проверить
/// движок «вживую» из скрипта иначе нечем. В релизной сборке этого кода нет.
enum SelfTest {
    static func run(engineID: SpeechEngineID, phrase: String) async -> String {
        do {
            let spoken = try await synthesize(phrase)
            defer { try? FileManager.default.removeItem(at: spoken) }

            let decoded = try await AudioFileDecoder.decodeToWav(spoken)
            defer { try? FileManager.default.removeItem(at: decoded.url) }

            let engine = await SpeechEngineFactory.engine(for: engineID)
            try await engine.prepare()
            let output = try await engine.transcribe(wavURL: decoded.url, language: "ru")
            return "OK: «\(output.text)»"
        } catch {
            return "FAIL: \(error.localizedDescription)"
        }
    }

    /// Пишет синтезированную речь в файл. `write` отдаёт буферы порциями,
    /// поэтому файл создаём по формату первого буфера.
    private static func synthesize(_ text: String) async throws -> URL {
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ru-RU")
        utterance.rate = 0.45

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("doka-selftest-\(UUID().uuidString).caf")

        return try await withCheckedThrowingContinuation { continuation in
            var file: AVAudioFile?
            var finished = false
            synthesizer.write(utterance) { buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength == 0 {
                    guard !finished else { return }
                    finished = true
                    continuation.resume(returning: url)
                    return
                }
                do {
                    if file == nil {
                        file = try AVAudioFile(forWriting: url, settings: pcm.format.settings)
                    }
                    try file?.write(from: pcm)
                } catch {
                    guard !finished else { return }
                    finished = true
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
#endif
