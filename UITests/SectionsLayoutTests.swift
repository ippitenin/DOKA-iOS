import XCTest

/// История, словарь и дашборд: нажатия, листы и возвраты ничего не сдвигают.
@MainActor
final class SectionsLayoutTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    private func open(_ index: Int, data: String = "few") -> XCUIApplication {
        let app = DemoApp.launch(data: data)
        app.tabBars.buttons.element(boundBy: index).tap()
        return app
    }

    func testHistoryRecordAndSelection() {
        let app = open(1)
        let layout = Layout(["excerpt", "history.select"], in: app)
        app.element("excerpt").tap()
        XCTAssertTrue(app.element("copy").appears(), "запись не открылась")
        let record = Layout(["copy"], in: app)
        app.element("copy").tap()
        record.assertUnchanged("скопировали текст записи")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.element("history.select").appears())
        layout.assertUnchanged("вернулись из записи")

        app.element("history.select").tap()
        XCTAssertTrue(app.staticTexts["Выбрано: 0"].appears(), "открытая запись осталась отмеченной")
        app.element("excerpt").tap()
        XCTAssertTrue(app.staticTexts["Выбрано: 1"].appears())
        app.navigationBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.element("history.select").appears())
        layout.assertUnchanged("закончили выбор")
    }

    func testHistorySwipeDeletesOnlyOneRow() {
        let app = open(1)
        // У карточки в дереве два узла с одним текстом, поэтому считаем тексты.
        func texts() -> Set<String> {
            Set(app.descendants(matching: .any).matching(identifier: "excerpt").allElementsBoundByIndex.map(\.label))
        }
        XCTAssertTrue(app.element("excerpt").appears())
        let before = texts()
        app.element("excerpt").swipeLeft()
        app.buttons["Удалить"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 0.8)
        let removed = before.subtracting(texts())
        XCTAssertFalse(removed.isEmpty, "карточка не удалилась")
        XCTAssertTrue(removed.allSatisfy { $0.hasPrefix("Отправь мне ссылку") }, "удалилось лишнее: \(removed)")
    }

    func testRuleIsAddedAndEdited() {
        let app = open(3, data: "empty")
        let layout = Layout(["dictionary.add", "dictionary.system"], in: app)
        app.element("dictionary.add").tap()
        let from = app.element("rule.from")
        XCTAssertTrue(from.appears())
        XCTAssertFalse(app.buttons["rule.save"].isEnabled, "пустое правило сохранять нельзя")
        let form = Layout(["rule.from", "rule.to", "rule.save"], in: app)
        from.typeText("дока")
        form.assertUnchanged("печатаем правило")
        app.element("rule.to").tap()
        app.element("rule.to").typeText("DOKA")
        app.element("rule.save").tap()
        XCTAssertTrue(app.element("dictionary.rule").appears(), "правило не появилось")
        layout.assertUnchanged("правило добавлено")
    }

    func testDashboardScrubbingMovesNothing() {
        let app = open(4, data: "many")
        app.swipeUp()
        let layout = Layout(["dashboard.trend"], in: app)
        let chart = app.element("dashboard.trend")
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: chart.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.6)))
        layout.assertUnchanged("провели пальцем по графику")
    }

    func testTypingTestOpensAndCloses() {
        let app = open(4)
        let layout = Layout(["dashboard.test"], in: app)
        app.element("dashboard.test").tap()
        XCTAssertTrue(app.element("test.status").appears())
        app.buttons["Готово"].firstMatch.tap()
        XCTAssertTrue(app.element("test.status").waitForNonExistence(timeout: 3))
        layout.assertUnchanged("закрыли тест печати")
    }

    /// Первый запуск: диктовок нет, а экран обязан занимать всю ширину.
    func testEmptyScreensFillTheWidth() {
        let app = DemoApp.launch(data: "empty")
        for (index, name) in [(1, "история"), (2, "файлы"), (4, "дашборд")] {
            app.tabBars.buttons.element(boundBy: index).tap()
            let scroll = index == 4 ? app.scrollViews.firstMatch : app.collectionViews.firstMatch
            XCTAssertTrue(scroll.appears(), name)
            XCTAssertEqual(scroll.frame.width, app.frame.width, accuracy: 1, "\(name): экран сжался")
        }
    }
}
