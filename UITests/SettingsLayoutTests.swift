import XCTest

/// Настройки: переключатели, выбор движка и возвраты ничего не сдвигают.
@MainActor
final class SettingsLayoutTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    func testTogglesMoveNothing() {
        let app = DemoApp.launch()
        app.element("home.settings").tap()
        let rows = ["settings.engine", "settings.language", "settings.setup"]
        let layout = Layout(rows, in: app)
        for index in 0..<min(app.switches.count, 4) where app.switches.element(boundBy: index).isHittable {
            app.switches.element(boundBy: index).tap()
            layout.assertUnchanged("переключатель \(index) нажат")
            app.switches.element(boundBy: index).tap()
            layout.assertUnchanged("переключатель \(index) возвращён")
        }
        app.element("settings.quickStart").tap()
        XCTAssertTrue(app.staticTexts["Кнопка действия"].appears())
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.element("settings.engine").appears())
        layout.assertUnchanged("открыли быстрый запуск и вернулись")
        app.element("settings.language").tap()
        app.buttons["Английский"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.element("settings.engine").appears())
        layout.assertUnchanged("сменили язык и вернулись")
    }

    func testEngineListStaysInPlace() {
        let app = DemoApp.launch()
        app.element("home.settings").tap()
        app.element("settings.engine").tap()
        let names = ["tinyasr", "Nexara", "Apple", "Whisper"]
        func rows() -> [CGRect] {
            names.map { name in app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.frame }
        }
        let before = rows()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Nexara'")).firstMatch.tap()
        XCTAssertEqual(rows(), before, "список движков сдвинулся")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'tinyasr'")).firstMatch.tap()
        XCTAssertEqual(rows(), before, "список движков сдвинулся")
    }

    /// «Быстрый запуск»: переключатель ничего не двигает, команда добавляется.
    func testQuickStart() {
        let app = DemoApp.launch()
        app.element("home.settings").tap()
        app.element("settings.quickStart").tap()
        XCTAssertTrue(app.element("quickStart.add").appears(), "готовой команды нет в сборке")
        app.swipeUp()
        let toggle = app.switches["Заканчивать самой"]
        XCTAssertTrue(toggle.appears())
        let layout = Layout(["quickStart.control", "quickStart.where"], in: app)
        for state in ["включили", "выключили"] {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            layout.assertUnchanged("\(state) остановку по паузе")
        }
        app.swipeDown()
        app.element("quickStart.add").tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].appears(), "лист «Поделиться» не открылся")
    }
}
