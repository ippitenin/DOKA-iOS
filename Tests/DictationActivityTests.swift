import XCTest
@testable import DOKA

/// Что видно на острове и до какого времени этому можно верить.
final class DictationActivityTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private var until: Date { now.addingTimeInterval(3600) }
    private let ready = DictationActivity.Phase.done(text: "да", copied: true)

    private func phase(_ state: DictationController.State, until: Date? = nil,
                       outcome: DictationActivity.Phase? = nil) -> DictationActivity.Phase? {
        LiveActivityController.phase(state: state, standbyUntil: until, outcome: outcome)
    }

    func testIdleShowsStandbyOrNothing() {
        XCTAssertNil(phase(.idle))
        XCTAssertEqual(phase(.idle, until: until), .standby(until: until))
    }

    /// Дежурство продлевается посреди записи и показ записи не перебивает.
    func testDictationIsAboveStandby() {
        XCTAssertEqual(phase(.recording(startedAt: now), until: until), .recording(since: now))
        XCTAssertEqual(phase(.transcribing, until: until), .transcribing)
        XCTAssertEqual(phase(.error(message: "тишина"), until: until), .failed(message: "тишина"))
    }

    func testOutcomeIsAboveStandbyButBelowNewRecording() {
        XCTAssertEqual(phase(.idle, until: until, outcome: ready), ready)
        XCTAssertEqual(phase(.idle, outcome: ready), ready)
        XCTAssertEqual(phase(.recording(startedAt: now), outcome: ready), .recording(since: now))
    }

    /// iOS закрыла DOKA, обновить остров некому: сам он устаревает вовремя.
    func testStaleDates() {
        XCTAssertEqual(DictationActivity.Phase.standby(until: until).staleDate(now: now), until)
        XCTAssertEqual(DictationActivity.Phase.recording(since: now).staleDate(now: now), now.addingTimeInterval(3600))
        XCTAssertLessThan(DictationActivity.Phase.transcribing.staleDate(now: now), until)
        XCTAssertLessThan(ready.staleDate(now: now), until)
    }

    /// ActivityKit принимает не больше 4 КБ.
    func testLongTextFitsActivityLimit() throws {
        let long = DictationActivity.Phase.done(String(repeating: "Щ", count: 20_000), copied: true)
        XCTAssertLessThan(try JSONEncoder().encode(long).count, 1_024)
        guard case .done(let text, _) = long else { return XCTFail("не тот вид") }
        XCTAssertTrue(text.hasSuffix("…"))
        XCTAssertEqual(DictationActivity.Phase.done("да", copied: true), ready)
    }

    func testOnlyKeyboardOriginIsKeyboard() {
        XCTAssertTrue(DictationOrigin.keyboard(request: nil).isKeyboard)
        XCTAssertFalse(DictationOrigin.command.isKeyboard)
        XCTAssertFalse(DictationOrigin.inApp.isKeyboard)
    }

    func testWakeAddressIsOurs() throws {
        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(schemes.contains(try XCTUnwrap(KeyboardChannel.wakeURL.scheme)))
        XCTAssertEqual(KeyboardChannel.wakeURL.host, "standby")
    }
}
