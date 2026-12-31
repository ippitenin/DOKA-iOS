import XCTest

/// Диктовка с клавиатуры DOKA в «Напоминаниях» для README. Всё настоящее: клавиатура,
/// полный доступ, запись, распознавание и вставка. Голос вместо микрофона из
/// файла. Запускает scripts/screenshots.sh, без папки и голоса ничего не делает.
@MainActor
final class KeyboardWalk: XCTestCase {
    private let environment = ProcessInfo.processInfo.environment
    private var isRussian: Bool { environment["DOKA_LANG"] != "en" }

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipIf(environment["DOKA_SHOTS"] == nil || environment["DOKA_VOICE"] == nil, "снимки не просили")
        executionTimeAllowance = 180
    }

    func testDictationInReminders() {
        addDokaKeyboard()
        allowFullAccess()

        // DOKA дежурит, как после «Включить DOKA» в клавиатуре.
        let doka = DemoApp.launch(language: isRussian ? "ru" : "en", environment: ["DOKA_VOICE": environment["DOKA_VOICE"]!])
        doka.open(URL(string: "doka://standby")!)
        sleep(2)

        let reminders = openReminders()
        openDokaKeyboard(in: reminders)
        // Подсказка о наборе, курсор и панель успокаиваются.
        sleep(2)
        shot("keyboard-idle")

        mark("start")
        sleep(1)
        reminders.element("record.start").tap()
        XCTAssertTrue(reminders.element("record.stop").appears())
        Thread.sleep(forTimeInterval: 1.6)
        shot("keyboard")
        Thread.sleep(forTimeInterval: 1.2)
        reminders.element("record.stop").tap()
        let text = NSPredicate(format: "value CONTAINS 'Figma' AND value CONTAINS 'Telegram'")
        XCTAssertTrue(reminders.descendants(matching: .any).matching(text).firstMatch.appears(within: 15), "текст не вставился")
        Thread.sleep(forTimeInterval: 2)
        mark("end")
        shot("keyboard-done")
    }

    /// Кнопка действия при обычной клавиатуре: запись видно на острове.
    func testIslandOverReminders() {
        // С DOKA в списке на системной клавиатуре появляется глобус.
        addDokaKeyboard()
        let doka = XCUIApplication()
        doka.launchEnvironment = ["DOKA_DEMO_ISLAND": "recording", "DOKA_DEMO_KEYBOARD": "added"]
        doka.launch()
        sleep(2)
        let reminders = openReminders()
        XCUIApplication(bundleIdentifier: "com.apple.springboard")
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.2)
        sleep(1)
        shot("action")
        doka.terminate()
    }

    /// Список с парой дел, курсор в пустой строке, клавиатура системная.
    private func openReminders() -> XCUIApplication {
        // С домашнего экрана: иначе в строке состояния стоит «назад в DOKA».
        XCUIDevice.shared.press(.home)
        sleep(1)
        let app = XCUIApplication(bundleIdentifier: "com.apple.reminders")
        app.launch()
        for _ in 0..<4 {
            let next = app.buttons.matching(NSPredicate(format: "label IN {'Continue', 'Продолжить', 'Not Now', 'Не сейчас'}")).firstMatch
            if next.waitForExistence(timeout: 2) { next.tap() } else { break }
        }
        // Дела прошлой съёмки.
        let old = app.cells.matching(NSPredicate(format: "identifier CONTAINS 'REMCDReminder'")).firstMatch
        for _ in 0..<12 where old.exists {
            old.swipeLeft()
            app.buttons.matching(NSPredicate(format: "label IN {'Delete', 'Удалить'}")).firstMatch.tap()
            sleep(1)
        }
        app.buttons.matching(NSPredicate(format: "label IN {'Reminder', 'New Reminder', 'Напоминание', 'Новое напоминание'}")).firstMatch.tap()
        sleep(1)
        openSystemKeyboard(in: app)
        for item in isRussian ? ["Созвон в 11:00", "Купить молоко и хлеб"] : ["Team call at 11", "Buy milk and bread"] {
            app.typeText(item + "\n")
        }
        return app
    }

    /// Время кадра для скрипта, который режет запись экрана.
    private func mark(_ name: String) {
        let url = URL(fileURLWithPath: environment["DOKA_SHOTS"]!).appendingPathComponent("\(name).time")
        try? "\(Date().timeIntervalSince1970)".write(to: url, atomically: true, encoding: .utf8)
    }

    private func shot(_ name: String) {
        let url = URL(fileURLWithPath: environment["DOKA_SHOTS"]!).appendingPathComponent("\(name).png")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        XCTAssertNoThrow(try XCUIScreen.main.screenshot().pngRepresentation.write(to: url))
    }
}
