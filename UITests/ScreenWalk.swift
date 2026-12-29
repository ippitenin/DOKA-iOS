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

    /// Включает клавиатуру DOKA через «Настройки», как это делает человек.
    private func enableKeyboard() {
        let system = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        app.buttons["Открыть Настройки"].firstMatch.tap()
        XCTAssertTrue(system.wait(for: .runningForeground, timeout: 5))
        let row = system.descendants(matching: .any)
            .matching(NSPredicate(format: "label IN {'Клавиатуры', 'Keyboards'}")).firstMatch
        if row.appears(within: 4) {
            row.tap()
            for index in 0..<2 {
                let toggle = system.switches.element(boundBy: index)
                guard toggle.appears(within: 2) else { break }
                if (toggle.value as? String) == "0" { toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap() }
                let allow = system.alerts.buttons.matching(NSPredicate(format: "label IN {'Разрешить', 'Allow'}")).firstMatch
                if allow.appears(within: 1) { allow.tap() }
            }
        }
        shot("системные-настройки")
        app.activate()
    }

    /// Настоящая клавиатура DOKA в поле «Проба».
    func testKeyboard() throws {
        app.element("home.settings").tap()
        app.element("settings.setup").tap()
        enableKeyboard()
        let field = app.element("setup.try")
        XCTAssertTrue(field.appears())
        while !field.isHittable { app.swipeUp() }
        field.tap()
        Thread.sleep(forTimeInterval: 1)
        for _ in 0..<3 where !app.element("keyboard.message").exists {
            // Глобус рисует система под клавиатурой, слева внизу.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.11, dy: 0.955)).tap()
            Thread.sleep(forTimeInterval: 1.2)
        }
        shot("клавиатура")
        XCTAssertTrue(app.element("keyboard.message").exists, "клавиатура DOKA не открылась")
    }
}
