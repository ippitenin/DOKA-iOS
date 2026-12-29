import XCTest

/// Главная: при нажатиях ничего не прыгает.
@MainActor
final class HomeLayoutTests: XCTestCase {
    private let blocks = ["home.header", "home.keyboard", "home.last", "record.start"]

    override func setUp() async throws { continueAfterFailure = true }

    func testDictationReturnsEverythingToItsPlace() {
        let app = DemoApp.launch()
        let layout = Layout(blocks, in: app)
        let start = layout["record.start"]
        app.element("record.start").tap()

        let drop = app.element("record.drop")
        XCTAssertTrue(drop.appears(within: 2))
        XCTAssertEqual(drop.frame.midX, start.midX, accuracy: 0.5, "капелька не на месте кнопки")
        XCTAssertEqual(drop.frame.midY, start.midY, accuracy: 0.5, "капелька не на месте кнопки")

        app.element("record.stop").tap()
        XCTAssertTrue(app.element("home.notice").appears(within: 3), "нет «Текст в буфере обмена»")
        layout.assertUnchanged("после диктовки, сообщение видно")
        XCTAssertTrue(app.element("home.notice").waitForNonExistence(timeout: 5))
        layout.assertUnchanged("сообщение ушло")
    }

    func testCancelReturnsEverythingToItsPlace() {
        let app = DemoApp.launch()
        let layout = Layout(blocks, in: app)
        app.element("record.start").tap()
        XCTAssertTrue(app.element("record.cancel").appears(within: 2))
        app.element("record.cancel").tap()
        XCTAssertTrue(app.element("record.start").appears(within: 2))
        layout.assertUnchanged("после отмены")
    }

    func testErrorDoesNotPushAnything() {
        let app = DemoApp.launch(result: "error")
        let layout = Layout(blocks, in: app)
        app.element("record.start").tap()
        app.element("record.stop").tap()
        XCTAssertTrue(app.element("home.notice").appears(within: 3))
        layout.assertUnchanged("ошибка на экране")
    }

    /// Первая в жизни диктовка: карточка была пустой.
    func testFirstDictationFillsReservedPlace() {
        let app = DemoApp.launch(data: "empty")
        let layout = Layout(blocks, in: app)
        app.element("record.start").tap()
        app.element("record.stop").tap()
        XCTAssertTrue(app.element("home.notice").appears(within: 3))
        layout.assertUnchanged("появился первый текст")
    }

    func testCopyButtonKeepsItsSize() {
        let app = DemoApp.launch()
        let layout = Layout(blocks + ["copy"], in: app)
        app.element("copy").tap()
        layout.assertUnchanged("нажали «Скопировать»")
    }

    func testStandbyToggleMovesNothing() {
        let app = DemoApp.launch()
        let layout = Layout(blocks, in: app)
        app.switches.firstMatch.tap()
        layout.assertUnchanged("включили дежурство")
        app.switches.firstMatch.tap()
        layout.assertUnchanged("выключили дежурство")
    }

    func testReturnFromSettingsAndTabs() {
        let app = DemoApp.launch()
        let layout = Layout(blocks, in: app)
        app.element("home.settings").tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.element("record.start").appears(within: 2))
        layout.assertUnchanged("вернулись из настроек")
        app.tabBars.buttons.element(boundBy: 4).tap()
        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.element("record.start").appears(within: 2))
        layout.assertUnchanged("вернулись из дашборда")
    }
}
