import SwiftUI
import XCTest
@testable import DOKA

final class SetupStatusTests: XCTestCase {
    func testKeyboardIsFoundByExactIdentifier() {
        let system = ["ru_RU@sw=Russian;hw=Automatic", "emoji@sw=Emoji"]
        XCTAssertFalse(SetupStatus.isKeyboardAdded("com.pitenin.doka", enabled: system))
        XCTAssertTrue(SetupStatus.isKeyboardAdded("com.pitenin.doka", enabled: system + ["com.pitenin.doka.keyboard"]))
    }

    /// iOS убирает клавиатуру из списка при обновлении. Это видно только по
    /// тому, что раньше она там была.
    func testLostKeyboardIsNotMistakenForNew() {
        XCTAssertEqual(SetupStatus.keyboard(isAdded: false, isReady: false, wasAdded: false), .missing)
        XCTAssertEqual(SetupStatus.keyboard(isAdded: false, isReady: true, wasAdded: true), .lost)
        XCTAssertEqual(SetupStatus.keyboard(isAdded: true, isReady: false, wasAdded: true), .added)
        XCTAssertEqual(SetupStatus.keyboard(isAdded: true, isReady: true, wasAdded: true), .ready)
    }

    /// Кнопка вибрирует и без разрешений, поэтому верить можно только запуску,
    /// который дошёл до DOKA.
    @MainActor
    func testShortcutRunIsRemembered() {
        let setup = SetupStatus.shared
        let before = setup.shortcutRan
        defer { setup.noteShortcutRun(at: before) }
        setup.noteShortcutRun(at: nil)
        XCTAssertNil(setup.shortcutRan)
        DictationController.shared.noteShortcutRun()
        XCTAssertEqual(try XCTUnwrap(setup.shortcutRan).timeIntervalSinceNow, 0, accuracy: 5)
        XCTAssertEqual(UserDefaults.standard.object(forKey: "shortcutRan") as? Date, setup.shortcutRan)
    }

    /// Отметка появляется, пока человек на неё смотрит: строка не растёт.
    @MainActor
    func testShortcutCheckKeepsItsHeight() {
        let setup = SetupStatus.shared
        let before = setup.shortcutRan
        defer { setup.noteShortcutRun(at: before) }
        for width in [343.0, 361, 408] {
            let heights = [nil, Date.now].map { date in
                setup.noteShortcutRun(at: date)
                return UIHostingController(rootView: ShortcutCheck()).sizeThatFits(in: CGSize(width: width, height: 1_000)).height
            }
            XCTAssertGreaterThan(heights[0], 50)
            XCTAssertEqual(heights[0], heights[1], "ширина \(width)")
        }
    }

    /// Пробная сборка стоит рядом с основной, их клавиатуры путать нельзя.
    func testTrialKeyboardIsNotMistakenForMain() {
        XCTAssertFalse(SetupStatus.isKeyboardAdded("com.pitenin.doka", enabled: ["com.pitenin.doka.trial.keyboard"]))
    }
}
