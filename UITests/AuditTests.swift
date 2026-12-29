import XCTest

/// Проверка доступности от Apple на каждом экране: мелкие цели для пальца,
/// элементы без подписи и с неверной ролью.
///
/// Обрезанный текст она тоже умеет искать (`.textClipped`), но на наших экранах
/// каждый прогон находит его в новом месте, где текст переносится целиком.
/// Поэтому обрезку смотрим глазами: `ScreenWalk` на крупном шрифте.
@MainActor
final class AuditTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    private func audit(_ app: XCUIApplication, _ screen: String) throws {
        try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .trait]) { issue in
            guard let element = issue.element, !element.frame.isEmpty else { return true }
            // Панель вкладок рисует система.
            let tabs = app.tabBars.firstMatch
            if !(tabs.exists && tabs.frame.contains(element.frame)) {
                XCTFail("\(screen): \(issue.compactDescription), «\(element.label)», \(element.frame)")
            }
            return true
        }
    }

    func testHome() throws { try audit(DemoApp.launch(), "главная") }

    func testHomeWithoutKeyboard() throws { try audit(DemoApp.launch(data: "empty", keyboard: "none"), "главная, пусто") }

    func testHistory() throws { try audit(section(1), "история") }

    func testDictionary() throws { try audit(section(3), "словарь") }

    func testDashboard() throws { try audit(section(4), "дашборд") }

    func testSettings() throws {
        let app = DemoApp.launch()
        app.element("home.settings").tap()
        try audit(app, "настройки")
        app.element("settings.engine").tap()
        try audit(app, "движок")
    }

    func testGuide() throws {
        let app = DemoApp.launch()
        app.element("home.settings").tap()
        app.element("settings.guide").tap()
        try audit(app, "справка")
        for topic in DemoApp.guideTopics {
            app.reach("guide.\(topic)").tap()
            try audit(app, "справка, \(topic)")
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    private func section(_ index: Int) -> XCUIApplication {
        let app = DemoApp.launch()
        app.tabBars.buttons.element(boundBy: index).tap()
        return app
    }

    func testRecording() throws {
        let app = DemoApp.launch()
        app.element("record.start").tap()
        XCTAssertTrue(app.element("record.stop").appears(within: 2))
        try audit(app, "запись")
    }

    func testFiles() throws {
        let app = DemoApp.launch(data: "many")
        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(app.element("files.card").appears())
        // Ячейка списка растёт вслед за шрифтом с задержкой, и замер Apple видит
        // её прежней. Крупный шрифт здесь проверяет `FilesLayoutTests`.
        try audit(app, "файлы")
        app.element("files.place").tap()
        XCTAssertTrue(app.element("files.options").appears())
        // Лист в половину экрана iOS рисует уменьшенным, размеры текста в нём
        // дробные, и замер обрезки ошибается на любой строке.
        try audit(app, "способ распознавания")
    }

    func testTranscript() throws {
        let app = DemoApp.launch(data: "many")
        app.tabBars.buttons.element(boundBy: 2).tap()
        app.element("library.row").tap()
        XCTAssertTrue(app.element("transcript.segment").appears())
        try audit(app, "запись")
    }
}
