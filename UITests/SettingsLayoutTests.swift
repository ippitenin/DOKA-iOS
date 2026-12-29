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
        app.element("settings.guide").tap()
        XCTAssertTrue(app.element("guide.app").appears())
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.element("settings.engine").appears())
        layout.assertUnchanged("открыли справку и вернулись")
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

    /// Справка: каждая страница открывается, список после неё на том же месте.
    func testGuidePagesOpenAndReturn() {
        let app = DemoApp.launch()
        app.element("home.settings").tap()
        app.element("settings.guide").tap()
        for topic in DemoApp.guideTopics {
            let row = app.reach("guide.\(topic)")
            let layout = Layout(DemoApp.guideTopics.map { "guide.\($0)" }, in: app)
            row.tap()
            XCTAssertTrue(row.disappears(), "страница \(topic) не открылась")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(row.appears())
            layout.assertUnchanged("вернулись со страницы \(topic)")
        }
    }

    /// «Кнопка действия»: переключатель ничего не двигает, команда добавляется.
    func testActionButtonGuide() {
        let app = DemoApp.launch()
        app.element("home.settings").tap()
        app.swipeUp()
        app.element("settings.actionButton").tap()
        XCTAssertTrue(app.element("guide.add").appears(), "готовой команды нет в сборке")
        app.swipeUp()
        app.swipeUp()
        let toggle = app.switches["Заканчивать самой"]
        XCTAssertTrue(toggle.appears())
        let layout = Layout(["guide.where", "guide.pause"], in: app)
        for state in ["включили", "выключили"] {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            layout.assertUnchanged("\(state) остановку по паузе")
        }
        app.swipeDown()
        app.swipeDown()
        app.element("guide.add").tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].appears(), "лист «Поделиться» не открылся")
    }

    /// Из справки в «Первые шаги» и обратно, а из них снова в справку.
    func testGuideAndSetupLeadToEachOther() {
        let app = DemoApp.launch()
        app.element("home.settings").tap()
        app.element("settings.guide").tap()
        app.element("guide.keyboard").tap()
        app.element("guide.setup").tap()
        XCTAssertTrue(app.element("setup.try").appears(), "«Первые шаги» не открылись")
        app.swipeUp()
        app.element("setup.guide").tap()
        XCTAssertTrue(app.element("guide.trouble").appears(), "справка из «Первых шагов» не открылась")
    }
}
