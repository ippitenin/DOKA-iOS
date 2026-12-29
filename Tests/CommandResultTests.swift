import XCTest
@testable import DOKA

/// Текст команды «Диктовать»: дождаться, не зависнуть и не затереть чужое.
@MainActor
final class CommandResultTests: XCTestCase {
    func testEveryoneWaitingGetsText() async {
        let result = CommandResult()
        async let first = result.wait(limit: nil)
        async let second = result.wait(limit: .seconds(5))
        try? await Task.sleep(for: .milliseconds(50))
        result.finish("Привет")
        let texts = await [first, second]
        XCTAssertEqual(texts, ["Привет", "Привет"])
    }

    func testWaitingEndsWithoutText() async {
        let result = CommandResult()
        let text = await result.wait(limit: .milliseconds(30))
        XCTAssertNil(text, "команде iOS даёт полминуты, дольше ждать нельзя")
        result.finish("опоздал")
    }

    func testClipboardRetryKeepsForeignText() {
        let date = Date(timeIntervalSince1970: 1_000)
        let retry = ClipboardRetry(text: "диктовка", date: date, changeCount: 7)
        XCTAssertTrue(retry.isWanted(now: date.addingTimeInterval(30), changeCount: 7))
        XCTAssertFalse(retry.isWanted(now: date.addingTimeInterval(30), changeCount: 8), "после неё что-то скопировали")
        XCTAssertFalse(retry.isWanted(now: date.addingTimeInterval(121), changeCount: 7))
    }
}
