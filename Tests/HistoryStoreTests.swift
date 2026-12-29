import XCTest
@testable import DOKA

/// История на диске: нечитаемый журнал не теряется, удалённое забывается.
@MainActor
final class HistoryStoreTests: XCTestCase {
    private var folder = URL.temporaryDirectory

    override func setUp() async throws {
        folder = URL.temporaryDirectory.appendingPathComponent("doka-history-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    func testRecordsSurviveRestart() {
        let store = HistoryStore(folder: folder)
        store.add(text: "Первая", duration: 1, language: "ru")
        store.add(text: "Вторая", duration: 1, language: "ru")
        XCTAssertEqual(HistoryStore(folder: folder).records.map(\.text), ["Вторая", "Первая"])
    }

    /// Раньше следующая же диктовка записывалась поверх нечитаемого журнала.
    func testBrokenJournalIsKeptAside() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "[{".write(to: folder.appendingPathComponent("history.json"), atomically: true, encoding: .utf8)
        let store = HistoryStore(folder: folder)
        store.add(text: "Новая", duration: 1, language: "ru")
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("history.broken.json"), encoding: .utf8), "[{")
        XCTAssertEqual(HistoryStore(folder: folder).records.map(\.text), ["Новая"])
    }

    /// «Очистить историю» стирает и отложенное: тексты в нём те же.
    func testClearErasesBrokenCopyToo() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "[{".write(to: folder.appendingPathComponent("history.json"), atomically: true, encoding: .utf8)
        let store = HistoryStore(folder: folder)
        XCTAssertTrue(store.canClear)
        store.clear()
        XCTAssertFalse(store.canClear)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("history.broken.json").path))
    }

    func testForgetsDeletedTexts() {
        let store = HistoryStore(folder: folder)
        let first = store.add(text: "Первая", duration: 1, language: "ru")
        store.add(text: "Вторая", duration: 1, language: "ru")
        var forgotten: [Set<String>?] = []
        store.onForget = { forgotten.append($0) }
        store.delete([first])
        store.clear()
        XCTAssertEqual(forgotten, [["Первая"], nil])
    }
}
