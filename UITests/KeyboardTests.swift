import XCTest

/// Настоящая клавиатура DOKA рядом с системной. Тест сам включает её в
/// Настройках симулятора, полный доступ для этого не нужен.
@MainActor
final class KeyboardTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        addDokaKeyboard()
    }

    /// Поле стоит прямо на клавиатуре. Окажись DOKA выше или ниже системной, оно
    /// сдвинулось бы, а вместе с ним и весь экран.
    func testSwitchingToDokaMovesNothing() {
        let app = DemoApp.launch(environment: ["DOKA_DEMO_STATE": "typing"])
        let field = app.element("probe")
        XCTAssertTrue(field.appears())
        openSystemKeyboard(in: app)
        let system = field.frame
        shoot("системная")
        // iOS помнит последнюю клавиатуру, а остальные тесты ждут системную.
        addTeardownBlock { @MainActor in self.openSystemKeyboard(in: app) }
        openDokaKeyboard(in: app)
        shoot("DOKA")
        XCTAssertEqual(field.frame.maxY, system.maxY, accuracy: 0.5,
                       "экран \(app.frame.size) подпрыгнул, поправить KeyboardHeight на эту разницу")
    }

    /// Поле не должно уходить с места даже на пару кадров. Первое открытие в
    /// только что запущенном приложении исключение: iOS сама ставит чужой
    /// клавиатуре свою высоту и через миг нашу (`KeyboardHeight`).
    func testOpeningAgainMovesNothing() throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("iOS 26 дёргает экран при каждом открытии чужой клавиатуры") }
        let app = launchProbe()
        openSystemKeyboard(in: app)
        let place = app.element("probe").frame
        let first = travel(in: app) { openDokaKeyboard(in: app) }
        XCTAssertEqual(app.element("probe").frame.maxY, place.maxY, accuracy: 0.5, "после первого открытия экран не вернулся на место")
        openSystemKeyboard(in: app)
        let again = travel(in: app) { openDokaKeyboard(in: app) }
        addTeardownBlock { @MainActor in self.openSystemKeyboard(in: app) }
        XCTAssertLessThanOrEqual(again, 0.5, "повторное открытие сдвинуло экран на \(again) pt, первое на \(first) pt")
    }

    private func launchProbe() -> XCUIApplication {
        let app = DemoApp.launch(environment: ["DOKA_DEMO_STATE": "typing"])
        XCTAssertTrue(app.element("probe").appears())
        return app
    }

    /// Насколько поле уходило с места, пока шло действие.
    private func travel(in app: XCUIApplication, during action: () -> Void) -> Double {
        let reach = app.element("probe.reach")
        reach.tap()
        action()
        let edges = reach.label.split(separator: " ").compactMap { Double($0) }
        guard edges.count == 2 else { XCTFail("поле не измерено: \(reach.label)"); return .infinity }
        return edges[1] - edges[0]
    }
}
