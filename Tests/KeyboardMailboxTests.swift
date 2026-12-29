import XCTest
@testable import DOKA

/// Ящик между приложением и клавиатурой. Ошибка здесь — чужой или старый
/// текст, вставленный в переписку.
final class KeyboardMailboxTests: XCTestCase {
    private var folder: URL!
    private var time = Date(timeIntervalSince1970: 1_000_000)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("mailbox-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private var mailbox: KeyboardMailbox { KeyboardMailbox(folder: folder, now: { self.time }) }

    func testKeyboardMarksItselfReadyOnce() throws {
        XCTAssertFalse(mailbox.isKeyboardReady)
        try mailbox.markKeyboardReady()
        XCTAssertTrue(mailbox.isKeyboardReady)
        XCTAssertNoThrow(try mailbox.markKeyboardReady())
        // Клавиатуру убрали из списка: полный доступ надо доказать заново.
        mailbox.forgetKeyboard()
        XCTAssertFalse(mailbox.isKeyboardReady)
        XCTAssertNoThrow(mailbox.forgetKeyboard())
    }

    func testEmptyMailboxGivesNothing() {
        XCTAssertNil(mailbox.freshRequest())
        XCTAssertNil(mailbox.takeReply())
    }

    func testReplyReachesItsRequestOnce() throws {
        let id = try mailbox.placeRequest()
        XCTAssertEqual(mailbox.freshRequest(), id)
        try mailbox.reply(to: id, with: .text("Привет"))
        XCTAssertEqual(mailbox.takeReply(), .text("Привет"))
        XCTAssertNil(mailbox.takeReply(), "второй раз тот же текст вставляться не должен")
    }

    func testForeignReplyIsIgnored() throws {
        let old = try mailbox.placeRequest()
        _ = try mailbox.placeRequest()
        try mailbox.reply(to: old, with: .text("ответ на прошлую просьбу"))
        XCTAssertNil(mailbox.takeReply())
    }

    func testNewRequestErasesPreviousReply() throws {
        let id = try mailbox.placeRequest()
        try mailbox.reply(to: id, with: .text("старый текст"))
        _ = try mailbox.placeRequest()
        XCTAssertNil(mailbox.takeReply())
    }

    func testStaleReplyIsErased() throws {
        let id = try mailbox.placeRequest()
        try mailbox.reply(to: id, with: .text("давно"))
        time += KeyboardMailbox.textLifetime + 1
        XCTAssertNil(mailbox.takeReply())
        XCTAssertNil(mailbox.pendingRequest, "по просроченной просьбе ждать нечего")
        time -= KeyboardMailbox.textLifetime + 1
        XCTAssertNil(mailbox.takeReply(), "просроченный ответ стирается насовсем")
    }

    func testCancelledRequestNeverGetsText() throws {
        let id = try mailbox.placeRequest()
        mailbox.cancelRequest()
        XCTAssertNil(mailbox.freshRequest())
        try mailbox.reply(to: id, with: .text("опоздал"))
        XCTAssertNil(mailbox.takeReply())
    }

    /// Сигнал спящему приложению система отдаёт при пробуждении. Без проверки
    /// запись включилась бы сама, когда пользователь просто открыл DOKA.
    func testOldRequestDoesNotStartRecording() throws {
        _ = try mailbox.placeRequest()
        time += KeyboardMailbox.requestLifetime + 1
        XCTAssertNil(mailbox.freshRequest())
    }

    func testLongDictationStillGetsItsText() throws {
        let id = try mailbox.placeRequest()
        time += 600
        try mailbox.reply(to: id, with: .text("десять минут речи"))
        XCTAssertEqual(mailbox.takeReply(), .text("десять минут речи"))
    }

    func testFailureCarriesReason() throws {
        let id = try mailbox.placeRequest()
        try mailbox.reply(to: id, with: .failure("Речь не распознана"))
        XCTAssertEqual(mailbox.takeReply(), .failure("Речь не распознана"))
    }

    // MARK: - Диктовка по команде

    func testCommandTextIsTakenOnce() throws {
        try mailbox.placeCommand(.text("Привет"))
        XCTAssertEqual(mailbox.takeCommand(), .text("Привет"))
        XCTAssertNil(mailbox.takeCommand(), "второй раз тот же текст вставляться не должен")
    }

    /// Жалоба 29.12.2026: клавиатура при открытии вставляла старый текст.
    func testOldCommandTextNeverAppears() throws {
        try mailbox.placeCommand(.text("минуту назад"))
        time += 61
        XCTAssertNil(mailbox.takeCommand())
        time -= 61
        XCTAssertNil(mailbox.takeCommand(), "просроченный текст стирается насовсем")
    }

    func testRunningCommandStaysVisible() throws {
        try mailbox.placeCommand(.recording)
        XCTAssertEqual(mailbox.takeCommand(), .recording)
        XCTAssertEqual(mailbox.takeCommand(), .recording, "клавиатуру могли закрыть и открыть снова")
        try mailbox.placeCommand(.transcribing)
        time += 31
        XCTAssertNil(mailbox.takeCommand(), "DOKA закрыли, ждать нечего")
    }

    func testUnclaimedCommandTextIsErased() throws {
        try mailbox.placeCommand(.text("никто не забрал"))
        mailbox.forgetStaleCommand()
        XCTAssertEqual(mailbox.takeCommand(), .text("никто не забрал"), "свежий текст ещё нужен")
        try mailbox.placeCommand(.text("никто не забрал"))
        time += 61
        mailbox.forgetStaleCommand()
        time -= 61
        XCTAssertNil(mailbox.takeCommand())
    }

    func testCommandAndOwnRequestDoNotMix() throws {
        let id = try mailbox.placeRequest()
        try mailbox.placeCommand(.text("по команде"))
        XCTAssertNil(mailbox.takeReply())
        try mailbox.reply(to: id, with: .text("по просьбе"))
        XCTAssertEqual(mailbox.takeCommand(), .text("по команде"))
        XCTAssertEqual(mailbox.takeReply(), .text("по просьбе"))
    }
}
