import XCTest

/// Настоящая диктовка через настоящие нажатия. Вместо микрофона файл, который
/// озвучил Mac (`scripts/ui-check.sh`), дальше всё как у человека: запись,
/// tinyasr, словарь, история, буфер обмена.
@MainActor
final class EndToEndTests: XCTestCase {
    /// «Отправь мне ссылку на макеты в телеграме», словарь пишет Telegram.
    private var voice = ""

    override func setUp() async throws {
        continueAfterFailure = false
        voice = ProcessInfo.processInfo.environment["DOKA_VOICE"] ?? ""
        try XCTSkipIf(voice.isEmpty, "запускайте через scripts/ui-check.sh, голос готовит он")
    }

    private func has(_ text: String, in element: XCUIElement, within timeout: TimeInterval = 15) -> Bool {
        let shown = NSPredicate(format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@", text, text)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: shown, object: element)], timeout: timeout) == .completed
    }

    func testSpeechBecomesTextEverywhere() {
        let app = DemoApp.launch(data: "empty", environment: ["DOKA_VOICE": voice])
        app.element("record.start").tap()
        XCTAssertTrue(app.element("record.stop").appears())
        Thread.sleep(forTimeInterval: 4)
        app.element("record.stop").tap()
        XCTAssertTrue(app.staticTexts["Текст в буфере обмена"].appears(within: 15), "не скопировалось")
        XCTAssertTrue(has("в Telegram", in: app.element("excerpt")), "на главной: \(app.element("excerpt").label)")

        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(has("в Telegram", in: app.element("excerpt")), "в истории: \(app.element("excerpt").label)")

        // Буфер обмена проверяем так, как им пользуются: вставкой.
        app.tabBars.buttons.element(boundBy: 0).tap()
        app.element("home.settings").tap()
        app.reach("settings.setup").tap()
        app.element("setup.tryButton").tap()
        let field = app.element("setup.try")
        XCTAssertTrue(app.keyboards.firstMatch.appears())
        field.press(forDuration: 1.2)
        XCTAssertTrue(app.menuItems["Вставить"].appears())
        app.menuItems["Вставить"].tap()
        XCTAssertTrue(has("в Telegram", in: field), "вставилось: \(field.value ?? "")")
    }

    func testCancelledSpeechLeavesNothing() {
        let app = DemoApp.launch(data: "empty", environment: ["DOKA_VOICE": voice])
        let empty = app.element("excerpt").label
        app.element("record.start").tap()
        XCTAssertTrue(app.element("record.cancel").appears())
        Thread.sleep(forTimeInterval: 2)
        app.element("record.cancel").tap()
        XCTAssertTrue(app.element("record.start").appears())
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(app.element("excerpt").label, empty)
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertFalse(app.element("excerpt").exists, "отменённая диктовка попала в историю")
    }

    func testFileBecomesTranscript() {
        let app = DemoApp.launch(data: "empty", environment: ["DOKA_VOICE": voice, "DOKA_FILE": voice])
        app.tabBars.buttons.element(boundBy: 2).tap()
        let row = app.element("library.row")
        XCTAssertTrue(row.appears(within: 30), "расшифровки нет в библиотеке")
        row.tap()
        // Словарь замен файлов не касается, слово остаётся как услышано.
        XCTAssertTrue(has("ссылку", in: app.element("transcript.segment")), app.element("transcript.segment").label)
        XCTAssertTrue(app.element("player.toggle").exists)
    }

    /// Кнопка «Включить DOKA» в клавиатуре открывает этот адрес. Без клавиатуры
    /// в списке он ничего не делает: его мог открыть кто угодно.
    func testWakeFromKeyboardStartsStandby() {
        let wake = URL(string: "doka://standby")!
        let stranger = DemoApp.launch(data: "empty", keyboard: "none", environment: ["DOKA_VOICE": voice])
        stranger.open(wake)
        XCTAssertFalse(stranger.staticTexts["Включено. Возвращайтесь к тексту"].appears(within: 3))

        let app = DemoApp.launch(data: "empty", environment: ["DOKA_VOICE": voice])
        app.open(wake)
        XCTAssertTrue(app.staticTexts["Включено. Возвращайтесь к тексту"].appears())
        let status = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Дежурит до'")).firstMatch
        XCTAssertTrue(status.appears(), "дежурство не включилось")
    }
}
