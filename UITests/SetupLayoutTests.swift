import XCTest

/// Подключение клавиатуры: каждому положению свои слова, ничего не прыгает.
@MainActor
final class SetupLayoutTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    func testLostKeyboardExplainsItself() {
        let app = DemoApp.launch(keyboard: "lost")
        let card = Layout(["home.keyboard", "home.last", "record.start"], in: app)
        app.element("home.keyboard").tap()
        XCTAssertTrue(app.staticTexts["Верните клавиатуру"].appears())
        XCTAssertFalse(app.staticTexts["Добро пожаловать в DOKA"].exists)
        XCTAssertTrue(app.element("setup.openSettings").exists)
        app.buttons["Позже"].tap()
        XCTAssertTrue(app.element("record.start").appears())
        card.assertUnchanged("закрыли первые шаги")
    }

    /// Карточка на главной одного размера, что бы в ней ни было написано.
    func testHomeCardKeepsItsPlace() {
        let new = Layout(["home.keyboard", "home.last"], in: DemoApp.launch(keyboard: "none"))
        let lost = Layout(["home.keyboard", "home.last"], in: DemoApp.launch(keyboard: "lost"))
        for name in ["home.keyboard", "home.last"] { XCTAssertEqual(new[name], lost[name], name) }
    }

    func testTryButtonOpensTheField() {
        let app = DemoApp.launch(keyboard: "added")
        app.element("home.settings").tap()
        app.element("settings.setup").tap()
        XCTAssertTrue(app.element("setup.tryButton").appears())
        app.element("setup.tryButton").tap()
        XCTAssertTrue(app.keyboards.firstMatch.appears())
        // Страница подъезжает следом за клавиатурой.
        let isAbove = NSPredicate { _, _ in
            app.element("setup.try").frame.maxY <= app.keyboards.firstMatch.frame.minY
        }
        wait(for: [XCTNSPredicateExpectation(predicate: isAbove, object: nil)], timeout: 4)
    }
}
