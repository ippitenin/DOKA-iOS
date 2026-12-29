import XCTest
@testable import DOKA

/// Дежурство: микрофон включён ровно столько, сколько обещано.
@MainActor
final class StandbyControllerTests: XCTestCase {
    private final class FakeMicrophone: StandbyMicrophone {
        var isStandbyRunning = false
        var isRecording = false
        var refuses = false
        func startStandby() throws {
            if refuses { throw AudioRecorder.RecorderError.noInputDevice }
            isStandbyRunning = true
        }
        func stopStandby() { isStandbyRunning = false }
    }

    private let microphone = FakeMicrophone()
    private var time = Date(timeIntervalSince1970: 1_000_000)
    private lazy var standby = StandbyController(microphone: microphone, now: { self.time })

    func testRunsForAnHour() {
        standby.resume()
        XCTAssertTrue(microphone.isStandbyRunning)
        XCTAssertEqual(standby.activeUntil, time + 3600)
        time += 3599
        standby.expireIfNeeded()
        XCTAssertTrue(standby.isActive)
        time += 1
        standby.expireIfNeeded()
        XCTAssertFalse(standby.isActive)
        XCTAssertFalse(microphone.isStandbyRunning)
    }

    func testDictationProlongsStandby() {
        standby.resume()
        time += 3000
        standby.extend()
        XCTAssertEqual(standby.activeUntil, time + 3600)
    }

    func testExtendDoesNotTurnMicrophoneOn() {
        standby.extend()
        XCTAssertFalse(standby.isActive)
        XCTAssertFalse(microphone.isStandbyRunning)
    }

    func testDoesNotExpireDuringRecording() {
        standby.resume()
        microphone.isRecording = true
        time += 4000
        standby.expireIfNeeded()
        XCTAssertTrue(standby.isActive)
    }

    func testRefusedMicrophoneIsReportedHonestly() {
        microphone.refuses = true
        standby.resume()
        XCTAssertFalse(standby.isActive)
    }

    func testLostMicrophoneIsRestored() {
        standby.resume()
        let until = standby.activeUntil
        time += 60
        microphone.isStandbyRunning = false
        standby.microphoneLost()
        XCTAssertTrue(microphone.isStandbyRunning)
        XCTAssertEqual(standby.activeUntil, until, "восстановление срок не продлевает")
    }

    func testUnrecoverableMicrophoneEndsStandby() {
        standby.resume()
        microphone.isStandbyRunning = false
        microphone.refuses = true
        standby.microphoneLost()
        XCTAssertFalse(standby.isActive)
    }

    func testStandbyReturnsAfterCallWithSameDeadline() {
        standby.resume()
        let until = standby.activeUntil
        microphone.isStandbyRunning = false
        microphone.refuses = true
        standby.microphoneLost()
        time += 300
        microphone.refuses = false
        standby.microphoneReturned()
        XCTAssertEqual(standby.activeUntil, until)
        XCTAssertTrue(microphone.isStandbyRunning)
    }

    func testCallDoesNotTurnOnMicrophoneByItself() {
        standby.microphoneReturned()
        XCTAssertFalse(microphone.isStandbyRunning)
        standby.resume()
        standby.stop()
        standby.microphoneReturned()
        XCTAssertFalse(microphone.isStandbyRunning)
    }

    func testStop() {
        standby.resume()
        standby.stop()
        XCTAssertFalse(standby.isActive)
        XCTAssertFalse(microphone.isStandbyRunning)
    }
}
