import XCTest

private let globe = NSPredicate(format: "label CONTAINS[c] 'next keyboard' OR label CONTAINS[c] 'следующая клавиатура'")

/// Настоящая клавиатура DOKA в симуляторе: подключить в Настройках, открыть
/// глобусом, вернуть системную.
@MainActor
extension XCTestCase {
    /// iOS открывает клавиатуру, которой пользовались последней. После прошлого
    /// прогона это DOKA, а бывает и другая чужая.
    func openSystemKeyboard(in app: XCUIApplication) {
        sleep(1)
        closeHint(in: app)
        for _ in 0..<4 where app.element("keyboard.message").exists || !app.keyboards.keys.firstMatch.exists {
            app.buttons.matching(globe).firstMatch.tap()
            sleep(1)
            closeHint(in: app)
        }
        XCTAssertTrue(app.keyboards.keys.firstMatch.appears(), "системная клавиатура не открылась")
    }

    /// Подсказки самой iOS: про глобус и про набор скольжением. Каждую новый
    /// симулятор показывает по разу, прямо поверх клавиатуры.
    private func closeHint(in app: XCUIApplication) {
        let hint = app.buttons.matching(NSPredicate(format: "label IN {'Continue', 'Продолжить'}")).firstMatch
        if hint.exists { hint.tap(); sleep(1) }
    }

    /// Глобус, долгое нажатие и DOKA в списке: короткое касание ходит между двумя
    /// последними клавиатурами и до новой может не дойти.
    func openDokaKeyboard(in app: XCUIApplication) {
        let message = app.element("keyboard.message")
        for _ in 0..<3 where !message.exists {
            app.buttons.matching(globe).firstMatch.press(forDuration: 1)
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

    func addDokaKeyboard() {
        // Список общий для всего симулятора, поэтому виден и отсюда.
        let added = UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? []
        if added.contains(where: { $0.hasSuffix(".doka.keyboard") }) { return }
        // Клавиатура появляется в Настройках, только когда приложение уже стоит.
        XCUIApplication().launch()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        openKeyboardList(in: settings)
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

    /// Без полного доступа клавиатура не дозовётся приложения.
    func allowFullAccess() {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        openKeyboardList(in: settings)
        settings.cells.matching(NSPredicate(format: "label BEGINSWITH 'DOKA'")).firstMatch.tap()
        let access = settings.switches.firstMatch
        XCTAssertTrue(access.appears(), "нет переключателя полного доступа")
        if access.value as? String != "1" {
            access.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            let allow = settings.alerts.buttons.matching(NSPredicate(format: "label IN {'Allow', 'Разрешить'}")).firstMatch
            if allow.appears() { allow.tap() }
            let isOn = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: access)
            XCTAssertEqual(XCTWaiter().wait(for: [isOn], timeout: 5), .completed, "полный доступ не включился")
        }
        settings.terminate()
    }

    private func openKeyboardList(in settings: XCUIApplication) {
        settings.launch()
        open("identifier == 'com.apple.settings.general'", in: settings)
        open("identifier == 'com.apple.settings.keyboard' OR label IN {'Keyboard', 'Клавиатура'}", in: settings)
        open("identifier == 'KEYBOARDS'", in: settings)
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

    func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
