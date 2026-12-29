import XCTest
@testable import DOKA

final class SetupStatusTests: XCTestCase {
    func testKeyboardIsFoundByExactIdentifier() {
        let system = ["ru_RU@sw=Russian;hw=Automatic", "emoji@sw=Emoji"]
        XCTAssertFalse(SetupStatus.isKeyboardAdded("com.pitenin.doka", enabled: system))
        XCTAssertTrue(SetupStatus.isKeyboardAdded("com.pitenin.doka", enabled: system + ["com.pitenin.doka.keyboard"]))
    }

    /// Пробная сборка стоит рядом с основной, их клавиатуры путать нельзя.
    func testTrialKeyboardIsNotMistakenForMain() {
        XCTAssertFalse(SetupStatus.isKeyboardAdded("com.pitenin.doka", enabled: ["com.pitenin.doka.trial.keyboard"]))
    }
}
