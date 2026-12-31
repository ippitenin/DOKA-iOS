import XCTest
@testable import DOKA

/// Готовность выбранного движка: чужая загрузка на экран не попадает.
@MainActor
final class ActiveEngineTests: XCTestCase {
    private final class FakeEngine: SpeechEngine {
        let id: SpeechEngineID
        var readiness: EngineReadiness
        var needsConsentToDownload = false
        var preparations = 0
        /// Пока не отпустят, подготовка идёт.
        private var gates: [CheckedContinuation<Void, Never>] = []

        init(_ id: SpeechEngineID, _ readiness: EngineReadiness) {
            self.id = id
            self.readiness = readiness
        }

        func prepare() async throws {
            preparations += 1
            await withCheckedContinuation { gates.append($0) }
            readiness = .ready
        }

        func finish() {
            gates.forEach { $0.resume() }
            gates = []
        }

        func transcribe(wavURL: URL, language: String?) async throws -> DictationOutput { throw EngineError.emptyResult }
        func release() {}
    }

    private let apple = FakeEngine(.appleSpeech, .preparing)
    private let tiny = FakeEngine(.tinyASR, .ready)
    private var settings: SettingsStore!

    override func setUp() async throws {
        let name = "ActiveEngineTests"
        UserDefaults.standard.removePersistentDomain(forName: name)
        settings = SettingsStore(defaults: UserDefaults(suiteName: name))
    }

    private func make(_ id: SpeechEngineID) -> ActiveEngine {
        settings.engineID = id
        return ActiveEngine(settings: settings) { [apple, tiny] in $0 == .tinyASR ? tiny : apple }
    }

    /// Ждём событие. Сколько оно займёт на занятом сервере, заранее не сказать.
    private func wait(for what: String, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(10)
        while !condition() {
            guard Date() < deadline else { return XCTFail("не дождались: \(what)") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    func testProgressIsShownUntilReady() async throws {
        let active = make(.appleSpeech)
        let preparation = Task { await active.prepare() }
        // Ход виден ещё до того, как движок начал. Отпустить его рано значит
        // ждать вечно.
        try await wait(for: "начала загрузки") { apple.preparations == 1 }
        apple.readiness = .downloading(0.4)
        try await wait(for: "хода загрузки") { active.readiness == .downloading(0.4) }
        apple.finish()
        await preparation.value
        XCTAssertEqual(active.readiness, .ready)
    }

    /// Прошлый движок ещё качает язык, а человек уже вернулся на tinyasr.
    func testAbandonedDownloadDoesNotLeak() async throws {
        let active = make(.appleSpeech)
        let preparation = Task { await active.prepare() }
        try await wait(for: "начала загрузки") { apple.preparations == 1 }
        settings.engineID = .tinyASR
        await active.prepare()
        apple.readiness = .failed("чужая ошибка")
        try await Task.sleep(for: .milliseconds(450))
        XCTAssertEqual(active.readiness, .ready)
        apple.finish()
        await preparation.value
        XCTAssertEqual(active.readiness, .ready)
    }

    func testSecondCallJoinsTheFirst() async throws {
        let active = make(.appleSpeech)
        let first = Task { await active.prepare() }
        let second = Task { await active.prepare() }
        try await wait(for: "начала загрузки") { apple.preparations > 0 }
        // Второму вызову тоже нужно время, чтобы дойти до движка.
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(apple.preparations, 1)
        apple.finish()
        await first.value
        await second.value
        XCTAssertEqual(active.readiness, .ready)
    }

    /// Полтора гигабайта качаем, только когда человек нажал «Скачать».
    func testBigDownloadWaitsForTheButton() async throws {
        apple.needsConsentToDownload = true
        apple.readiness = .needsDownload
        let active = make(.appleSpeech)
        await active.prepare()
        XCTAssertEqual(apple.preparations, 0)
        let download = Task { await active.prepare(download: true) }
        try await wait(for: "начала загрузки") { apple.preparations == 1 }
        apple.finish()
        await download.value
        XCTAssertEqual(active.readiness, .ready)
    }

    /// Метки лежат в сохранённых историях: по ним находится название движка.
    func testEveryEngineIsFoundByItsTag() {
        XCTAssertEqual(SpeechEngineID.allCases.map(\.tag), ["tinyasr", "nexara", "apple", "whisperkit"])
        for engine in SpeechEngineID.allCases { XCTAssertEqual(SpeechEngineID(tag: engine.tag), engine) }
        XCTAssertNil(SpeechEngineID(tag: "неизвестный"))
    }

    func testUnsupportedEngineIsReplaced() async {
        apple.readiness = .unsupported("нет в симуляторе")
        let active = make(.appleSpeech)
        await active.prepare()
        XCTAssertEqual(settings.engineID, .tinyASR)
        XCTAssertEqual(active.readiness, .ready)
    }
}
