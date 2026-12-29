import XCTest

/// Остров и экран блокировки во всех состояниях, чтобы посмотреть глазами:
///   TEST_RUNNER_DOKA_SHOTS=/папка TEST_RUNNER_DOKA_LANG=ru scripts/ui-check.sh IslandWalk
/// Без папки ничего не делает. Нужен iPhone с Dynamic Island.
@MainActor
final class IslandWalk: XCTestCase {
    private let environment = ProcessInfo.processInfo.environment
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws { try XCTSkipIf(environment["DOKA_SHOTS"] == nil, "снимки не просили") }

    func testStandby() { walk("standby") }
    func testRecording() { walk("recording") }
    func testTranscribing() { walk("transcribing") }
    func testDone() { walk("done") }
    func testFailed() { walk("failed") }

    private func walk(_ phase: String) {
        let app = XCUIApplication()
        app.launchEnvironment = ["DOKA_DEMO_ISLAND": phase, "DOKA_DEMO_KEYBOARD": "added"]
        let language = environment["DOKA_LANG"] ?? "ru"
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "ru" ? "ru_RU" : "en_US"]
        app.launch()
        Thread.sleep(forTimeInterval: 2)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        shot("\(phase)-1-свёрнут")
        let island = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035))
        island.press(forDuration: 1.2)
        Thread.sleep(forTimeInterval: 0.8)
        shot("\(phase)-2-раскрыт")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        // Центр уведомлений рисует ту же карточку, что экран блокировки.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.001))
            .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.8)))
        Thread.sleep(forTimeInterval: 1.2)
        shot("\(phase)-3-блокировка")
        app.terminate()
    }

    private func shot(_ name: String) {
        guard let folder = environment["DOKA_SHOTS"] else { return }
        let url = URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        XCTAssertNoThrow(try XCUIScreen.main.screenshot().pngRepresentation.write(to: url))
    }
}
