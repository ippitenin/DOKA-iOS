import XCTest
@testable import DOKA

/// Слова tinyasr во фрагменты, экспорт с именами спикеров.
final class FileTranscriptionTests: XCTestCase {
    private func words(_ json: String) -> [TranscriptWord] {
        var words: [TranscriptWord] = []
        TinyASRText.append(piece: json, to: &words)
        return words
    }

    // MARK: - Слова

    func testPiecesGrowOneListOfWords() {
        var list = words(#"[{"text":"Добрый","start":0.1,"end":0.5}]"#)
        TinyASRText.append(piece: #"[{"text":"день","start":0.6,"end":0.9},{"text":".","start":0.9,"end":0.9,"join":true}]"#, to: &list)
        XCTAssertEqual(list, [TranscriptWord(text: "Добрый", start: 0.1, end: 0.5),
                              TranscriptWord(text: "день.", start: 0.6, end: 0.9)])
    }

    func testBrokenPieceAndEmptyWordsAreSkipped() {
        XCTAssertEqual(words("не json"), [])
        XCTAssertEqual(words(#"[{"text":"\n\n","start":1,"end":1,"join":true}]"#), [])
    }

    func testTimeNeverGoesBack() {
        let list = words(#"[{"text":"а","start":5,"end":4},{"text":"б","start":3,"end":3.5}]"#)
        XCTAssertEqual(list.map(\.start), [5, 5])
        XCTAssertTrue(list.allSatisfy { $0.end >= $0.start })
    }

    // MARK: - Фрагменты

    /// Предложения по пять секунд, `gap` секунд тишины после `gapAfter`-го.
    private func speech(sentences: Int, gapAfter: Int = -1, gap: Double = 0) -> FileSpeech {
        var list: [TranscriptWord] = []
        var time = 0.0
        for index in 0..<sentences {
            list.append(TranscriptWord(text: "Фраза", start: time, end: time + 2))
            list.append(TranscriptWord(text: "\(index).", start: time + 2, end: time + 4.8))
            time += 5 + (index == gapAfter ? gap : 0)
        }
        return FileSpeech(words: list, language: "ru")
    }

    func testDetailChangesFragments() {
        let stored = StoredTranscript(TinyASRText.transcript(speech(sentences: 48), duration: 240))
        XCTAssertEqual(stored.rawSegments.count, 1)
        XCTAssertEqual([TimestampDetail.coarse, .medium, .fine].map { stored.toResult(detail: $0).segments.count }, [4, 8, 24])
        XCTAssertEqual(stored.toResult(detail: .medium).segments[1].start, 30, accuracy: 0.01)
    }

    func testLongPauseAlwaysStartsNewFragment() {
        let result = TinyASRText.transcript(speech(sentences: 4, gapAfter: 1, gap: 20), duration: 45)
        XCTAssertEqual(result.withDetail(.coarse).segments.map(\.start), [0, 30])
        XCTAssertEqual(result.fullText, "Фраза 0. Фраза 1.\n\nФраза 2. Фраза 3.")
    }

    func testNoWordIsLost() {
        let source = speech(sentences: 100, gapAfter: 40, gap: 9)
        let result = TinyASRText.transcript(source, duration: 520)
        let all = source.words.map(\.text).joined(separator: " ")
        for detail in [TimestampDetail.coarse, .medium, .fine] {
            XCTAssertEqual(result.withDetail(detail).segments.map(\.text).joined(separator: " "), all)
        }
    }

    // MARK: - Громкость порциями

    func testMeterInPartsEqualsWholeRecording() {
        let samples = (0..<160_000).map { Float(sin(Double($0) * 0.2)) * Float($0 % 16_000) / 3_200_000 }
        var meter = TinyASRGain.Meter()
        for start in stride(from: 0, to: samples.count, by: 32_000) { meter.add(Array(samples[start..<start + 32_000])) }
        XCTAssertEqual(meter.level, TinyASRGain.level(of: samples))
        XCTAssertEqual(TinyASRGain.amplify(samples, by: TinyASRGain.gain(for: meter.level)), TinyASRGain.apply(to: samples))
    }

    // MARK: - Экспорт

    private var dialog: StoredTranscript {
        let segments = [TranscriptSegment(speaker: "speaker_0", start: 0, end: 2, text: "Привет."),
                        TranscriptSegment(speaker: "speaker_1", start: 2, end: 4, text: "Здравствуй.")]
        return StoredTranscript(TranscriptResult(fullText: "Привет. Здравствуй.", language: "ru", duration: 4, segments: segments,
                                                 rawSegments: segments, words: [], llmOutput: nil))
    }

    func testSpeakerNamesReachEveryFormat() {
        let names = ["speaker_0": "Анна"]
        let second = SpeakerName.displayName(for: "speaker_1")
        XCTAssertEqual(TranscriptExport.text.content(dialog, detail: .medium, names: names), "Анна: Привет.\n\(second): Здравствуй.")
        for format in TranscriptExport.allCases {
            let text = format.content(dialog, detail: .medium, names: names)
            XCTAssertTrue(text.contains("Анна: Привет."), text)
            XCTAssertFalse(text.contains("speaker_"), text)
        }
    }

    func testSubtitlesAreShorterThanFragments() {
        let stored = StoredTranscript(TinyASRText.transcript(speech(sentences: 12), duration: 60))
        let srt = TranscriptExport.srt.content(stored, detail: .coarse, names: [:])
        XCTAssertEqual(srt.components(separatedBy: " --> ").count - 1, 12)
        XCTAssertTrue(TranscriptExport.vtt.content(stored, detail: .coarse, names: [:]).hasPrefix("WEBVTT"))
        XCTAssertEqual(TranscriptExport.timestamps.content(stored, detail: .coarse, names: [:]).split(separator: "\n").count, 1)
    }

    func testFileNamesAreSafe() {
        XCTAssertEqual(TranscriptExport.srt.fileName(for: "Созвон 29/12: итоги"), "Созвон 29-12- итоги.srt")
        XCTAssertEqual(TranscriptExport.text.fileName(for: "  "), "transcript.txt")
        XCTAssertLessThan(TranscriptExport.vtt.fileName(for: String(repeating: "я", count: 300)).utf8.count, 255)
        XCTAssertEqual(Set(TranscriptExport.allCases.map { $0.fileName(for: "Запись") }).count, 4)
    }

    func testActiveFragment() {
        let starts = [0.0, 10, 20]
        XCTAssertNil(SegmentTimeline.activeIndex(starts: [], time: 1))
        XCTAssertEqual([0.0, 9.9, 10, 500].map { SegmentTimeline.activeIndex(starts: starts, time: $0) }, [0, 0, 1, 2])
    }
}
