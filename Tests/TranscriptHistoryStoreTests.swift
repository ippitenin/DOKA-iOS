import XCTest
@testable import DOKA

/// Библиотека на диске: перенос старого журнала, правки, удаление.
@MainActor
final class TranscriptHistoryStoreTests: XCTestCase {
    private var folder = URL.temporaryDirectory

    override func setUp() async throws {
        folder = URL.temporaryDirectory.appendingPathComponent("doka-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private let result: TranscriptResult = {
        let segments = [TranscriptSegment(speaker: "speaker_1", start: 0, end: 2, text: "Да."),
                        TranscriptSegment(speaker: "speaker_0", start: 2, end: 4, text: "Нет."),
                        TranscriptSegment(speaker: "speaker_1", start: 4, end: 6, text: "Да.")]
        return TranscriptResult(fullText: "Да. Нет. Да.", language: "ru", duration: nil, segments: segments,
                                rawSegments: segments, words: [])
    }()

    private func body(_ id: UUID) -> URL { folder.appendingPathComponent("transcripts/\(id.uuidString).json") }

    /// Журнал первых сборок: текст внутри, новых полей нет.
    func testOldJournalMovesToSeparateFiles() async throws {
        let id = UUID()
        let old = """
        [{"id":"\(id.uuidString)","fileName":"Встреча.m4a","date":788000000,"status":{"done":{}},"provider":"nexara","duration":6,
          "result":{"fullText":"Да. Нет.","rawSegments":[{"speaker":"speaker_0","start":0,"end":2,"text":"Да. Нет."}],"words":[]}},
         {"id":"\(UUID().uuidString)","fileName":"Сбой.mp3","date":787000000,"status":{"error":{"_0":"Нет сети"}},"provider":"nexara"}]
        """
        let journal = folder.appendingPathComponent(TranscriptHistoryStore.fileName)
        try old.write(to: journal, atomically: true, encoding: .utf8)

        let store = TranscriptHistoryStore(folder: folder)
        XCTAssertEqual(store.records.map(\.displayTitle), ["Встреча", "Сбой"])
        XCTAssertEqual(store.records[0].speakers, ["speaker_0"])
        XCTAssertEqual(store.records[1].status, .error("Нет сети"))
        let text = await store.transcript(id)?.fullText
        XCTAssertEqual(text, "Да. Нет.")
        XCTAssertFalse(try String(contentsOf: journal, encoding: .utf8).contains("fullText"))
        // Второй запуск читает уже новый вид.
        let again = await TranscriptHistoryStore(folder: folder).transcript(id)?.fullText
        XCTAssertEqual(again, "Да. Нет.")
    }

    func testBrokenJournalIsKeptAside() throws {
        let journal = folder.appendingPathComponent(TranscriptHistoryStore.fileName)
        try "{".write(to: journal, atomically: true, encoding: .utf8)
        let store = TranscriptHistoryStore(folder: folder)
        XCTAssertTrue(store.records.isEmpty)
        store.addPending(fileName: "а.m4a", provider: "tinyasr")
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("transcripts.broken.json"), encoding: .utf8), "{")
        // О звуке прежних записей знал только он, чистить папку рано и после
        // перезапуска.
        XCTAssertFalse(store.knowsAllAudio)
        XCTAssertFalse(TranscriptHistoryStore(folder: folder).knowsAllAudio)
    }

    /// Нечитаемый текст уходит вместе с записью, копий рядом не остаётся.
    func testBrokenTextIsDeletedWithItsRecord() async throws {
        let store = TranscriptHistoryStore(folder: folder)
        let id = store.addPending(fileName: "а.m4a", provider: "tinyasr")
        try "{".write(to: body(id), atomically: true, encoding: .utf8)
        let text = await store.transcript(id)
        XCTAssertNil(text)
        store.delete(id)
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("transcripts").path)
        XCTAssertEqual(left, [])
    }

    func testEditsSurviveRestart() async {
        let store = TranscriptHistoryStore(folder: folder)
        let id = store.addPending(fileName: "запись.m4a", provider: "tinyasr")
        await store.markDone(id, result: result)
        XCTAssertEqual(store.record(id)?.speakers, ["speaker_1", "speaker_0"])
        XCTAssertEqual(store.record(id)?.duration, 6)
        store.rename(id, to: "  Созвон ")
        store.renameSpeaker("speaker_1", in: id, to: "Анна")
        let record = TranscriptHistoryStore(folder: folder).record(id)
        XCTAssertEqual(record?.displayTitle, "Созвон")
        XCTAssertEqual(record?.speakerName("speaker_1"), "Анна")
        store.rename(id, to: " ")
        store.renameSpeaker("speaker_1", in: id, to: "")
        XCTAssertEqual(store.record(id)?.displayTitle, "запись")
        XCTAssertNil(store.record(id)?.speakerNames)
    }

    func testDeleteRemovesTextAndAudio() async throws {
        let store = TranscriptHistoryStore(folder: folder)
        let id = store.addPending(fileName: "запись.m4a", provider: "tinyasr")
        let wav = folder.appendingPathComponent("звук.wav")
        try WavWriter.silenceWav(duration: 1).write(to: wav)
        let audio = await AudioStore.files.encode(wavURL: wav, recordID: id)
        await store.markDone(id, result: result, audioFileName: audio)
        let url = try XCTUnwrap(store.audioURL(id))
        XCTAssertTrue(FileManager.default.fileExists(atPath: body(id).path))
        store.delete(id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: body(id).path))
        XCTAssertTrue(TranscriptHistoryStore(folder: folder).records.isEmpty)
    }

    func testResultOfDeletedRecordLeavesNothing() async {
        let store = TranscriptHistoryStore(folder: folder)
        let id = store.addPending(fileName: "запись.m4a", provider: "tinyasr")
        store.delete(id)
        await store.markDone(id, result: result)
        XCTAssertTrue(store.records.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: body(id).path))
    }

    func testUnfinishedLocalFileIsMarkedAfterRestart() {
        let id = TranscriptHistoryStore(folder: folder).addPending(fileName: "запись.m4a", provider: "tinyasr")
        let store = TranscriptHistoryStore(folder: folder)
        store.resumePendingJobs()
        XCTAssertEqual(store.record(id)?.status, .error(L("transcribe.async.interrupted")))
    }
}
