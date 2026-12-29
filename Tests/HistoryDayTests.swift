import XCTest
@testable import DOKA

final class HistoryDayTests: XCTestCase {
    private func record(_ hoursAgo: Double, from now: Date) -> TranscriptionRecord {
        TranscriptionRecord(id: UUID(), text: "т", date: now.addingTimeInterval(-hoursAgo * 3600), duration: 1, language: "ru",
                            speechDuration: nil, model: nil, provider: nil, microphone: nil, transcriptionTime: nil, audioFileName: nil)
    }

    func testRecordsAreGroupedByDayInOrder() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 3 * 3600)!
        // 29.12.2026 12:00 по Москве.
        let noon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 12))!
        let days = HistoryDay.group([record(1, from: noon), record(11, from: noon), record(13, from: noon), record(40, from: noon)],
                                    calendar: calendar)
        XCTAssertEqual(days.map(\.records.count), [2, 1, 1])
        XCTAssertEqual(days.map { calendar.component(.day, from: $0.date) }, [29, 28, 27])
    }

    func testEmptyHistoryHasNoDays() {
        XCTAssertTrue(HistoryDay.group([]).isEmpty)
    }
}
