import Foundation

/// Расшифровка в файлах для «Поделиться». Форматы строит `TranscriptFormatter`,
/// здесь имена файлов, имена спикеров и нарезка субтитров.
enum TranscriptExport: CaseIterable, Identifiable {
    case text, timestamps, srt, vtt

    var id: Self { self }

    var title: String {
        switch self {
        case .text: return L("transcribe.format.plain")
        case .timestamps: return L("transcribe.format.timestamps")
        case .srt: return L("transcribe.format.srt")
        case .vtt: return L("transcribe.format.vtt")
        }
    }

    /// Субтитр читают за несколько секунд, полминуты текста на экран не поместится.
    static let subtitles = TranscriptSegmentSplitter.Config(targetChunkDuration: 5, splitThreshold: 6, hardBreakDuration: 7)

    func content(_ stored: StoredTranscript, detail: TimestampDetail, names: [String: String]) -> String {
        let result = stored.toResult(detail: detail).namingSpeakers(names)
        switch self {
        case .text: return TranscriptFormatter.bySpeaker(result)
        case .timestamps: return TranscriptFormatter.textWithTimestampsAndSpeakers(result)
        case .srt: return TranscriptFormatter.srt(result.split(Self.subtitles))
        case .vtt: return TranscriptFormatter.vtt(result.split(Self.subtitles))
        }
    }

    func fileName(for title: String) -> String {
        let base = Self.safeName(title)
        switch self {
        case .text: return "\(base).txt"
        case .timestamps: return "\(base), \(L("transcribe.format.timestamps").lowercased()).txt"
        case .srt: return "\(base).srt"
        case .vtt: return "\(base).vtt"
        }
    }

    /// Имя для файла: без разделителей пути и не длиннее 80 знаков.
    static func safeName(_ title: String) -> String {
        let cleaned = title.map { "/:\\".contains($0) || $0.isNewline ? "-" : String($0) }.joined()
        let limited = String(cleaned.prefix(80)).trimmingCharacters(in: .whitespacesAndNewlines)
        return limited.isEmpty ? "transcript" : limited
    }

    /// Пишет все форматы во временную папку записи, прежние файлы убирает.
    static func write(_ stored: StoredTranscript, record: FileTranscriptRecord, detail: TimestampDetail) -> [Self: URL] {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("export", isDirectory: true).appendingPathComponent(record.id.uuidString, isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var urls: [Self: URL] = [:]
        for format in allCases {
            let url = folder.appendingPathComponent(format.fileName(for: record.displayTitle))
            let text = format.content(stored, detail: detail, names: record.speakerNames ?? [:])
            if (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil { urls[format] = url }
        }
        return urls
    }
}

extension TranscriptResult {
    /// Имена, заданные человеком, вместо серверных. Дальше их не нарезают
    /// заново через `withDetail`: он собирает фрагменты из исходных.
    func namingSpeakers(_ names: [String: String]) -> TranscriptResult {
        guard !names.isEmpty else { return self }
        func named(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
            segments.map { segment in
                TranscriptSegment(speaker: segment.speaker.map { names[$0] ?? $0 }, start: segment.start,
                                  end: segment.end, text: segment.text)
            }
        }
        return TranscriptResult(fullText: fullText, language: language, duration: duration, segments: named(segments),
                                rawSegments: named(rawSegments), words: words, llmOutput: llmOutput)
    }

    /// Своя нарезка, мимо уровней `TimestampDetail`.
    func split(_ config: TranscriptSegmentSplitter.Config) -> TranscriptResult {
        TranscriptResult(fullText: fullText, language: language, duration: duration,
                         segments: TranscriptSegmentSplitter.split(segments: rawSegments, words: words, config: config),
                         rawSegments: rawSegments, words: words, llmOutput: llmOutput)
    }
}

/// Какой фрагмент звучит сейчас. Перенесено из DOKA-macOS.
enum SegmentTimeline {
    /// Последний фрагмент, начавшийся не позже `time`. Плеер тикает 20 раз в
    /// секунду, а фрагментов бывают сотни, поэтому поиск двоичный.
    static func activeIndex(starts: [Double], time: Double) -> Int? {
        guard time.isFinite, let first = starts.first, time >= first else { return nil }
        var low = 0
        var high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if starts[mid] <= time { low = mid } else { high = mid - 1 }
        }
        return low
    }
}
