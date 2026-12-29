import XCTest

/// «Файлы» и страница записи: при нажатиях ничего не прыгает.
@MainActor
final class FilesLayoutTests: XCTestCase {
    private let blocks = ["files.action", "files.place", "library.title"] + (DemoApp.knowsCardFrames ? ["files.card"] : [])

    override func setUp() async throws { continueAfterFailure = true }

    private func files(_ data: String = "few", result: String? = nil, language: String = "ru") -> XCUIApplication {
        let app = DemoApp.launch(data: data, result: result, language: language)
        app.tabBars.buttons.element(boundBy: 2).tap()
        return app
    }

    private func record() -> XCUIApplication {
        let app = files()
        app.element("library.row").tap()
        XCTAssertTrue(app.element("transcript.segment").appears())
        return app
    }

    private func waitForDetail(_ app: XCUIApplication, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let detail = app.staticTexts.matching(NSPredicate(format: "identifier == 'files.detail' AND label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(detail.appears(within: 8), "нет подписи «\(text)»", file: file, line: line)
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: - Карточка файла

    func testWholeWayMovesNothing() {
        let app = files()
        let layout = Layout(blocks, in: app)
        if DemoApp.knowsCardFrames {
            XCTAssertEqual(layout["files.card"].minX, 16, accuracy: 0.5)
            XCTAssertEqual(layout["files.card"].maxX, app.frame.width - 16, accuracy: 0.5)
        }
        app.element("files.action").tap()
        XCTAssertTrue(app.element("files.clear").appears())
        layout.assertUnchanged("файл выбран")
        app.element("files.action").tap()
        waitForDetail(app, "Распознаю файл")
        layout.assertUnchanged("идёт распознавание")
        keep("running")
        waitForDetail(app, "Расшифровка готова")
        layout.assertUnchanged("готово")
        keep("done")
        app.element("files.action").tap()
        XCTAssertTrue(app.element("transcript.segment").appears())
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.element("files.clear").appears())
        layout.assertUnchanged("вернулись из записи")
        app.element("files.clear").tap()
        layout.assertUnchanged("файл убрали")
    }

    func testCancelKeepsFileAndPlaces() {
        let app = files("empty")
        app.element("files.action").tap()
        XCTAssertTrue(app.element("files.clear").appears())
        let layout = Layout(blocks, in: app)
        app.element("files.action").tap()
        waitForDetail(app, "Распознаю файл")
        app.element("files.action").tap()
        XCTAssertTrue(app.element("files.clear").appears())
        layout.assertUnchanged("отменили")
        XCTAssertFalse(app.element("library.row").exists, "отменённая расшифровка осталась в библиотеке")
    }

    func testErrorMovesNothing() {
        let app = files(result: "error")
        app.element("files.action").tap()
        let layout = Layout(blocks, in: app)
        app.element("files.action").tap()
        waitForDetail(app, "Речь не распознана")
        layout.assertUnchanged("ошибка")
        keep("error")
    }

    func testPlaceSwitchMovesNothing() {
        let app = files()
        let page = Layout(blocks, in: app)
        app.element("files.place").tap()
        let layout = Layout(["files.options", "files.place.picker", "files.language"], in: app)
        keep("options-device")
        app.segmentedControls.buttons["Nexara"].tap()
        layout.assertUnchanged("выбрали Nexara")
        keep("options-nexara")
        app.element("files.options.done").tap()
        XCTAssertTrue(app.element("files.options").waitForNonExistence(timeout: 3))
        page.assertUnchanged("закрыли лист")
    }

    /// Крупный шрифт: строки растут, кнопка остаётся в карточке.
    func testLargeTextGrows() {
        let normal = Layout(["files.place", "library.row"], in: files())
        let app = DemoApp.launch(arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        app.tabBars.buttons.element(boundBy: 2).tap()
        let large = Layout(["files.card", "files.action", "files.place"], in: app)
        XCTAssertGreaterThan(large["files.place"].height, normal["files.place"].height + 20)
        guard DemoApp.knowsCardFrames else { return }
        XCTAssertTrue(large["files.card"].contains(large["files.action"]))
        XCTAssertEqual(large["files.card"].maxX, app.frame.width - 16, accuracy: 0.5)
    }

    // MARK: - Библиотека

    func testDeleteAsksFirst() {
        let app = files()
        app.element("library.row").swipeLeft()
        let delete = app.buttons["Удалить"].firstMatch
        XCTAssertTrue(delete.appears(within: 2))
        keep("swipe")
        delete.tap()
        XCTAssertTrue(app.alerts.firstMatch.appears(within: 2))
        app.alerts.buttons["Отмена"].tap()
        XCTAssertTrue(app.element("library.row").exists)
        app.element("library.row").swipeLeft()
        app.buttons["Удалить"].firstMatch.tap()
        app.alerts.buttons["Удалить"].tap()
        XCTAssertTrue(app.element("library.row").waitForNonExistence(timeout: 3))
    }

    // MARK: - Запись

    func testRecordStaysInPlace() {
        let app = record()
        let layout = Layout(["transcript.header", "transcript.controls", "transcript.player", "copy"], in: app)
        app.element("player.toggle").tap()
        layout.assertUnchanged("звук пошёл")
        app.element("transcript.segment").tap()
        layout.assertUnchanged("нажали на фрагмент")
        keep("playing")
        app.element("player.toggle").tap()
        app.element("copy").tap()
        layout.assertUnchanged("скопировали")
        app.segmentedControls.buttons["Мелко"].tap()
        layout.assertUnchanged("сменили детализацию")
        app.element("transcript.share").tap()
        XCTAssertTrue(app.buttons["Субтитры SRT"].appears(within: 3))
        keep("share")
    }

    func testSpeakerGetsName() {
        let app = record()
        let layout = Layout(["transcript.speaker", "transcript.controls"], in: app)
        app.element("transcript.speaker").tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.appears(within: 2))
        XCTAssertEqual(field.value as? String, "Спикер 1")
        field.tap()
        field.typeText(" Анна")
        app.alerts.buttons["Сохранить"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'transcript.segment' AND label CONTAINS 'Анна'")).firstMatch.appears(within: 3))
        layout.assertUnchanged("имя спикера сменилось")
    }
}
