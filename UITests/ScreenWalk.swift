import XCTest

/// Обход всех экранов со снимками, чтобы посмотреть на них глазами:
///   TEST_RUNNER_DOKA_SHOTS=/папка TEST_RUNNER_DOKA_LANG=ru TEST_RUNNER_DOKA_DATA=few \
///     scripts/ui-check.sh ScreenWalk
/// Без папки ничего не делает.
@MainActor
final class ScreenWalk: XCTestCase {
    private let environment = ProcessInfo.processInfo.environment
    private var app: XCUIApplication!
    private var step = 0

    override func setUp() async throws {
        try XCTSkipIf(environment["DOKA_SHOTS"] == nil, "снимки не просили")
        app = DemoApp.launch(data: environment["DOKA_DATA"] ?? "few", language: environment["DOKA_LANG"] ?? "ru")
    }

    private func shot(_ name: String) {
        guard let folder = environment["DOKA_SHOTS"] else { return }
        Thread.sleep(forTimeInterval: 0.6)
        step += 1
        let url = URL(fileURLWithPath: folder).appendingPathComponent(String(format: "%02d-%@.png", step, name))
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        XCTAssertNoThrow(try XCUIScreen.main.screenshot().pngRepresentation.write(to: url))
    }

    private func tab(_ index: Int) { app.tabBars.buttons.element(boundBy: index).tap() }
    private func back() { app.navigationBars.buttons.firstMatch.tap() }

    func testHistory() {
        tab(1)
        shot("история")
        let cards = app.descendants(matching: .any).matching(identifier: "excerpt")
        guard cards.firstMatch.exists else { return }
        cards.element(boundBy: 0).tap()
        shot("запись")
        back()
        app.buttons["history.select"].tap()
        cards.element(boundBy: 0).tap()
        cards.element(boundBy: 1).tap()
        shot("выбор")
    }

    func testDictionary() {
        tab(3)
        shot("словарь")
        app.element("dictionary.add").tap()
        shot("новое-правило")
        app.element("rule.cancel").tap()
        let rule = app.element("dictionary.rule")
        if rule.appears(within: 1) {
            rule.tap()
            shot("правка-правила")
            app.element("rule.cancel").tap()
        }
        app.element("dictionary.system").tap()
        shot("системный-словарь")
    }

    func testDashboard() {
        tab(4)
        shot("дашборд")
        app.swipeUp()
        shot("дашборд-низ")
        app.swipeDown()
        let test = app.element("dashboard.test")
        guard test.exists else { return }
        if !test.isHittable { app.swipeUp() }
        test.tap()
        shot("тест-печати")
    }

    /// Содержимое посреди прокрутки: видно, как оно уходит под шапку и под
    /// панель вкладок.
    func testEdges() {
        for (index, name) in [(1, "история"), (2, "файлы"), (3, "словарь"), (4, "дашборд")] {
            tab(index)
            scrollHalfway()
            shot("край-\(name)")
        }
        tab(0)
        app.element("home.settings").tap()
        scrollHalfway()
        shot("край-настройки")
        app.element("settings.setup").tap()
        _ = app.element("setup.try").appears()
        scrollHalfway()
        shot("край-первые-шаги")
    }

    func testSetup() {
        for keyboard in ["none", "lost", "added"] {
            app = DemoApp.launch(data: environment["DOKA_DATA"] ?? "few", keyboard: keyboard, language: environment["DOKA_LANG"] ?? "ru")
            shot("главная-\(keyboard)")
            app.element("home.settings").tap()
            app.element("settings.setup").tap()
            _ = app.element("setup.try").appears()
            shot("первые-шаги-\(keyboard)")
        }
        app.element("setup.tryButton").tap()
        shot("первые-шаги-проба")
    }

    private func scrollHalfway() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    func testGuide() {
        app.element("home.settings").tap()
        app.element("settings.guide").tap()
        shot("справка")
        for topic in DemoApp.guideTopics {
            app.reach("guide.\(topic)").tap()
            shot("справка-\(topic)")
            if ["keyboard", "actionButton", "control", "trouble"].contains(topic) {
                app.swipeUp()
                shot("справка-\(topic)-низ")
            }
            back()
        }
    }

    func testSettings() {
        app.element("home.settings").tap()
        shot("настройки")
        app.element("settings.engine").tap()
        shot("движок")
        back()
        app.element("settings.language").tap()
        shot("язык")
        back()
        app.swipeUp()
        shot("настройки-низ")
        app.element("settings.about").tap()
        shot("о-doka")
    }
}
