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

    /// Пробная сборка стоит рядом с основной, их клавиатуры путать нельзя.
    func testTrialKeyboardIsNotMistakenForMain() {
        XCTAssertFalse(SetupStatus.isKeyboardAdded("com.pitenin.doka", enabled: ["com.pitenin.doka.trial.keyboard"]))
    }
}
