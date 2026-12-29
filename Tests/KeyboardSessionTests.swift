import XCTest
@testable import DOKA

/// Поведение кнопки клавиатуры: она не должна обещать запись, которой нет,
/// и не должна замолкать навсегда.
final class KeyboardSessionTests: XCTestCase {
    private var session = KeyboardSession()

    func testNormalDictation() {
        XCTAssertEqual(session.handle(.tap), .sendRequest)
        XCTAssertEqual(session.state, .starting)
        XCTAssertNil(session.handle(.started))
        XCTAssertEqual(session.state, .recording)
        XCTAssertEqual(session.handle(.tap), .sendStop)
        XCTAssertEqual(session.state, .transcribing)
        XCTAssertEqual(session.handle(.reply(.text("Привет"))), .insert("Привет"))
        XCTAssertEqual(session.state, .idle)
        XCTAssertEqual(session.message, .inserted)
    }

    func testRecordingIsShownOnlyAfterConfirmation() {
        _ = session.handle(.tap)
        XCTAssertNotEqual(session.message, .recording)
        _ = session.handle(.started)
        XCTAssertEqual(session.message, .recording)
    }

    func testSilentAppIsExplained() {
        _ = session.handle(.tap)
        XCTAssertNotNil(session.timeout)
        XCTAssertEqual(session.handle(.timedOut), .cancelRequest)
        XCTAssertEqual(session.state, .idle)
        XCTAssertEqual(session.message, .notResponding)
        XCTAssertEqual(session.handle(.tap), .sendRequest, "после ошибки можно попробовать снова")
    }

    func testMissingTextIsExplained() {
        _ = session.handle(.tap); _ = session.handle(.started); _ = session.handle(.tap)
        XCTAssertNotNil(session.timeout)
        XCTAssertEqual(session.handle(.timedOut), .cancelRequest)
        XCTAssertEqual(session.message, .noText)
        XCTAssertEqual(session.state, .idle)
    }

    func testRecordingHasNoTimeLimit() {
        _ = session.handle(.tap); _ = session.handle(.started)
        XCTAssertNil(session.timeout)
    }

    func testFailureReturnsButton() {
        _ = session.handle(.tap)
        XCTAssertNil(session.handle(.reply(.failure("Нет микрофона"))))
        XCTAssertEqual(session.state, .idle)
        XCTAssertEqual(session.message, .failed("Нет микрофона"))
    }

    func testImpatientTapsAreIgnored() {
        _ = session.handle(.tap)
        XCTAssertNil(session.handle(.tap))
        XCTAssertEqual(session.state, .starting)
        _ = session.handle(.started); _ = session.handle(.tap)
        XCTAssertNil(session.handle(.tap))
        XCTAssertEqual(session.state, .transcribing)
    }

    func testHidingKeyboardStopsRecording() {
        _ = session.handle(.tap); _ = session.handle(.started)
        XCTAssertEqual(session.handle(.hidden), .sendStop, "микрофон не должен писать без клавиатуры")
        XCTAssertEqual(session.state, .transcribing)
    }

    func testHidingIdleKeyboardDoesNothing() {
        XCTAssertNil(session.handle(.hidden))
        XCTAssertEqual(session.state, .idle)
    }

    func testTextAfterReopeningIsInserted() {
        // Клавиатуру выгрузили, пока шло распознавание: новая начинает с покоя.
        XCTAssertEqual(session.handle(.reply(.text("Дождалась"))), .insert("Дождалась"))
    }

    func testCancelDropsDictationInAnyBusyState() {
        for steps in [[KeyboardSession.Event.tap], [.tap, .started], [.tap, .started, .tap]] {
            var session = KeyboardSession()
            for step in steps { _ = session.handle(step) }
            XCTAssertEqual(session.handle(.cancel), .sendCancel)
            XCTAssertEqual(session.state, .idle)
            XCTAssertEqual(session.message, .cancelled)
        }
    }

    func testCancelInIdleDoesNothing() {
        var session = KeyboardSession()
        XCTAssertNil(session.handle(.cancel))
        XCTAssertEqual(session.message, .none)
    }

    // MARK: - Диктовка по команде

    func testCommandIsShownAndInserted() {
        XCTAssertNil(session.handle(.command(.recording)))
        XCTAssertEqual(session.state, .recording)
        XCTAssertNil(session.handle(.command(.transcribing)))
        XCTAssertEqual(session.state, .transcribing)
        XCTAssertEqual(session.handle(.command(.text("Привет"))), .insert("Привет"))
        XCTAssertEqual(session.state, .idle)
        XCTAssertFalse(session.followsCommand)
    }

    /// Запись начала кнопка действия, и смена клавиатуры её не останавливает.
    func testHidingKeyboardKeepsCommandRecording() {
        _ = session.handle(.command(.recording))
        XCTAssertNil(session.handle(.hidden))
        XCTAssertEqual(session.state, .idle)
        XCTAssertEqual(session.message, .none)
    }

    func testCommandCanBeStoppedAndCancelledFromKeyboard() {
        _ = session.handle(.command(.recording))
        XCTAssertEqual(session.handle(.tap), .sendStop)
        XCTAssertEqual(session.handle(.command(.text("Готово"))), .insert("Готово"))
        _ = session.handle(.command(.recording))
        XCTAssertEqual(session.handle(.cancel), .sendCancel)
        XCTAssertEqual(session.state, .idle)
    }

    func testOwnDictationIgnoresCommand() {
        _ = session.handle(.tap); _ = session.handle(.started)
        XCTAssertNil(session.handle(.command(.text("чужой"))))
        XCTAssertEqual(session.state, .recording)
        XCTAssertEqual(session.handle(.hidden), .sendStop, "своя запись без клавиатуры не продолжается")
    }

    func testLostCommandReleasesButton() {
        _ = session.handle(.command(.transcribing))
        XCTAssertNotNil(session.timeout)
        XCTAssertEqual(session.handle(.timedOut), .cancelRequest)
        XCTAssertEqual(session.message, .noText)
        XCTAssertNil(session.handle(.command(.failure("Речь не распознана"))))
        XCTAssertEqual(session.message, .failed("Речь не распознана"))
    }
}
