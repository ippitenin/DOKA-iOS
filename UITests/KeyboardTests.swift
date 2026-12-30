import XCTest

/// Настоящая клавиатура DOKA рядом с системной. Тест сам включает её в
/// Настройках симулятора, полный доступ для этого не нужен.
@MainActor
final class KeyboardTests: XCTestCase {
    private static let globe = NSPredicate(format: "label CONTAINS[c] 'next keyboard' OR label CONTAINS[c] 'следующая клавиатура'")

    override func setUp() async throws {
        continueAfterFailure = false
        addKeyboard()
    }

    /// Поле стоит прямо на клавиатуре. Окажись DOKA выше или ниже системной, оно
    /// сдвинулось бы, а вместе с ним и весь экран.
    func testSwitchingToDokaMovesNothing() {
        let app = DemoApp.launch(environment: ["DOKA_DEMO_STATE": "typing"])
        let field = app.element("probe")
        XCTAssertTrue(field.appears())
        openSystem(in: app)
        let system = field.frame
        shoot("системная")
        // iOS помнит последнюю клавиатуру, а остальные тесты ждут системную.
        addTeardownBlock { @MainActor in self.openSystem(in: app) }
        openDoka(in: app)
        shoot("DOKA")
        XCTAssertEqual(field.frame.maxY, system.maxY, accuracy: 0.5,
                       "экран \(app.frame.size) подпрыгнул, поправить KeyboardHeight на эту разницу")
    }

    /// iOS открывает клавиатуру, которой пользовались последней. После прошлого
    /// прогона это DOKA.
    private func openSystem(in app: XCUIApplication) {
        sleep(1)
        for _ in 0..<3 where app.element("keyboard.message").exists {
            app.buttons.matching(Self.globe).firstMatch.tap()
            sleep(1)
        }
        let hint = app.buttons.matching(NSPredicate(format: "label IN {'Continue', 'Продолжить'}")).firstMatch
        if hint.exists { hint.tap(); sleep(1) }
        XCTAssertTrue(app.keyboards.keys.firstMatch.appears(), "системная клавиатура не открылась")
    }

    /// Глобус, долгое нажатие и DOKA в списке: короткое касание ходит между двумя
    /// последними клавиатурами и до новой может не дойти.
    private func openDoka(in app: XCUIApplication) {
        let message = app.element("keyboard.message")
        for _ in 0..<3 where !message.exists {
            app.buttons.matching(Self.globe).firstMatch.press(forDuration: 1)
            let row = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'DOKA'")).firstMatch
            guard row.appears() else { continue }
            // Координатой: список лежит поверх клавиатуры, и касание элемента
            // на маленьком экране уходит под него.
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
            if message.appears() { sleep(1); return }
        }
        if message.exists { return }
        shoot("не нашли")
        XCTFail("клавиатура DOKA не открылась")
    }

    private func addKeyboard() {
        // Список общий для всего симулятора, поэтому виден и отсюда.
        let added = UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? []
        if added.contains(where: { $0.hasSuffix(".doka.keyboard") }) { return }
        // Клавиатура появляется в Настройках, только когда приложение уже стоит.
        XCUIApplication().launch()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        open("identifier == 'com.apple.settings.general'", in: settings)
        open("identifier == 'com.apple.settings.keyboard' OR label IN {'Keyboard', 'Клавиатура'}", in: settings)
        open("identifier == 'KEYBOARDS'", in: settings)
        // Строка списка: «DOKA» есть и в строке состояния, там это «назад в DOKA».
        let ours = NSPredicate(format: "label BEGINSWITH 'DOKA'")
        if !settings.cells.matching(ours).firstMatch.waitForExistence(timeout: 2) {
            open("identifier == 'AddNewKeyboard'", in: settings)
            let row = settings.cells.matching(ours).firstMatch
            XCTAssertTrue(row.appears(), "DOKA нет среди новых клавиатур")
            row.tap()
            XCTAssertTrue(settings.cells["AddNewKeyboard"].appears())
            XCTAssertTrue(settings.cells.matching(ours).firstMatch.appears(), "клавиатура не добавилась")
        }
        settings.terminate()
    }

    private func open(_ predicate: String, in settings: XCUIApplication) {
        let row = settings.cells.matching(NSPredicate(format: predicate)).firstMatch
        let button = settings.buttons.matching(NSPredicate(format: predicate)).firstMatch
        for _ in 0..<6 {
            for item in [row, button] where item.waitForExistence(timeout: 1) && item.isHittable {
                item.tap()
                // Экран сменился, и строки больше нет. Иначе касание ушло в прокрутку.
                if item.waitForNonExistence(timeout: 3) || !item.isHittable { return }
            }
            settings.swipeUp(velocity: .slow)
        }
        shoot("Настройки")
        XCTFail("в Настройках не открылось: \(predicate)")
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
