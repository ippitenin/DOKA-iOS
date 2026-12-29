import Foundation

/// Разбор ответов Nexara. С говорящими и без них приходит одна и та же форма, у
/// фрагментов лишь появляется `speaker`.
enum NexaraResponse {
    private struct Transcription: Decodable {
        struct Segment: Decodable {
            let start: Double?
            let end: Double?
            let text: String?
            let speaker: String?
        }
        struct Word: Decodable {
            let word: String?
            let start: Double?
            let end: Double?
        }
        let text: String?
        let language: String?
        let duration: Double?
        let segments: [Segment]?
        let words: [Word]?
    }

    /// Ответ на опрос задачи: `{job_id, status, result, error, …}`.
    static func jobStatus(_ data: Data) throws -> NexaraClient.JobStatus {
        let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        switch envelope?["status"] as? String {
        case "in_progress":
            return .inProgress
        case "complete":
            guard let result = envelope?["result"], JSONSerialization.isValidJSONObject(result),
                  let inner = try? JSONSerialization.data(withJSONObject: result) else { break }
            return .complete(try transcript(inner))
        case "error":
            return .failed(message(envelope?["error"]) ?? L("error.badResponse"))
        default:
            break
        }
        systemLog("не удалось разобрать ответ о задаче: \(logPreview(data))")
        throw NexaraError.badResponse
    }

    /// Вид поля `error` не описан: бывает и строка, и объект.
    private static func message(_ value: Any?) -> String? {
        if let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) { return text.isEmpty ? nil : text }
        guard let value, JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func transcript(_ data: Data) throws -> TranscriptResult {
        guard let decoded = try? JSONDecoder().decode(Transcription.self, from: data) else {
            systemLog("не удалось разобрать расшифровку: \(logPreview(data))")
            throw NexaraError.badResponse
        }
        let segments: [TranscriptSegment] = (decoded.segments ?? []).compactMap { segment in
            let text = trimmed(segment.text)
            guard !text.isEmpty else { return nil }
            let speaker = trimmed(segment.speaker)
            return TranscriptSegment(speaker: speaker.isEmpty ? nil : speaker,
                                     start: segment.start ?? 0, end: segment.end ?? 0, text: text)
        }
        let whole = trimmed(decoded.text)
        let fullText = whole.isEmpty ? segments.map(\.text).joined(separator: " ") : whole
        guard !fullText.isEmpty else { throw NexaraError.emptyText }
        // Ответ разобрался, но формой не тот: без записи в журнал сбой сервера
        // выглядел бы как нули на экране.
        if segments.allSatisfy({ $0.start == 0 && $0.end == 0 }) {
            systemLog("расшифровка без фрагментов или без времени: \(logPreview(data))")
        }
        let words: [TranscriptWord] = (decoded.words ?? []).compactMap { word in
            let text = trimmed(word.word)
            guard !text.isEmpty, let start = word.start, let end = word.end,
                  start.isFinite, end.isFinite, start >= 0, end >= start else { return nil }
            return TranscriptWord(text: text, start: start, end: end)
        }.sorted { $0.start < $1.start }
        return TranscriptResult(fullText: fullText, language: decoded.language, duration: decoded.duration,
                                segments: segments, rawSegments: segments, words: words)
    }

    private static func trimmed(_ text: String?) -> String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
}
