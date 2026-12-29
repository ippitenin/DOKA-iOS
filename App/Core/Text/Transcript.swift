import Foundation

/// Фрагмент расшифровки с временем. Говорящий известен, только если его искали.
struct TranscriptSegment: Equatable, Codable {
    let speaker: String?
    let start: Double       // секунды
    let end: Double
    let text: String
}

/// Слово с временем. По ним `TranscriptSegmentSplitter` режет длинные фрагменты,
/// поэтому смена детализации не требует нового распознавания.
struct TranscriptWord: Equatable, Codable {
    let text: String
    let start: Double       // секунды
    let end: Double
}

/// Расшифровка файла: полный текст и фрагменты. Из неё строятся все виды
/// выгрузки (`TranscriptFormatter`).
struct TranscriptResult: Equatable {
    let fullText: String
    let language: String?
    let duration: Double?
    /// Что на экране: `rawSegments` после нарезки.
    let segments: [TranscriptSegment]
    /// Как отдал движок, источник для нарезки.
    let rawSegments: [TranscriptSegment]
    let words: [TranscriptWord]

    /// Различали ли говорящих.
    var hasSpeakers: Bool { segments.contains { ($0.speaker?.isEmpty == false) } }

    /// Другая детализация, всегда от `rawSegments`.
    func withDetail(_ detail: TimestampDetail) -> TranscriptResult {
        let displayed = detail.config.map {
            TranscriptSegmentSplitter.split(segments: rawSegments, words: words, config: $0)
        } ?? rawSegments
        return TranscriptResult(fullText: fullText, language: language, duration: duration,
                                segments: displayed, rawSegments: rawSegments, words: words)
    }
}
