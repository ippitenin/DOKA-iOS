import XCTest
@testable import DOKA

/// Запись по команде кончается сама. Оборвать фразу хуже, чем подождать лишнее.
final class PauseDetectorTests: XCTestCase {
    private var detector = PauseDetector()
    private var noise = SystemRandomNumberGenerator()

    /// Сколько секунд прошло до конца записи; nil: запись продолжается.
    private func play(_ decibels: Float, for seconds: TimeInterval, gaps: Float? = nil) -> TimeInterval? {
        let buffer = 0.0213
        var time = 0.0
        while time < seconds {
            time += buffer
            // Между словами слышен фон: пятая часть времени.
            let isGap = gaps != nil && time.truncatingRemainder(dividingBy: 0.75) < 0.15
            let level = (isGap ? gaps! : decibels) + Float.random(in: -1.5...1.5, using: &noise)
            if detector.add(decibels: level, duration: buffer) { return time }
        }
        return nil
    }

    func testStopsThreeSecondsAfterSpeech() throws {
        XCTAssertNil(play(-60, for: 1))
        XCTAssertNil(play(-25, for: 8, gaps: -58))
        let stop = try XCTUnwrap(play(-60, for: 10))
        XCTAssertEqual(stop, PauseDetector.pause, accuracy: 0.5)
    }

    func testShortThinkingPauseIsNotTheEnd() {
        XCTAssertNil(play(-25, for: 4, gaps: -58))
        XCTAssertNil(play(-60, for: 2.4))
        XCTAssertNil(play(-25, for: 4, gaps: -58))
    }

    func testSpeechFromTheFirstMomentIsHeard() throws {
        XCTAssertNil(play(-25, for: 12, gaps: -55), "речь без вступительной тишины не фон")
        XCTAssertNotNil(play(-58, for: 5))
    }

    func testWhisperIsHeard() throws {
        XCTAssertNil(play(-58, for: 1))
        XCTAssertNil(play(-46, for: 20, gaps: -57), "шёпот всего на 12 дБ громче комнаты")
        XCTAssertNotNil(play(-58, for: 5))
    }

    func testNoisyStreet() throws {
        XCTAssertNil(play(-38, for: 1))
        XCTAssertNil(play(-18, for: 10, gaps: -38))
        XCTAssertNotNil(play(-38, for: 6), "уличный шум после речи тоже тишина")
    }

    func testClickDoesNotRestartPause() throws {
        XCTAssertNil(play(-25, for: 5, gaps: -58))
        XCTAssertNil(play(-60, for: 2))
        XCTAssertNil(play(-20, for: 0.02))
        let stop = try XCTUnwrap(play(-60, for: 5))
        XCTAssertLessThan(stop, 1.5)
    }

    func testForgottenRecordingEnds() throws {
        let stop = try XCTUnwrap(play(-60, for: 40))
        XCTAssertEqual(stop, PauseDetector.patience, accuracy: 0.5)
    }
}
