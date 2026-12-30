import XCTest
@testable import DOKA

/// Диктовка от нажатия до текста. Вместо микрофона файл с голосом, дальше всё
/// настоящее: запись, tinyasr, словарь, история, буфер обмена и ящик клавиатуры.
@MainActor
final class DictationFlowTests: XCTestCase {
    private let dictation = DictationController.shared
    private let settings = SettingsStore.shared
    private let history = HistoryStore.shared
    private var voice: URL!

    private static var spoken: URL?

    override func setUp() async throws {
        // Синтез речи долгий, фраза на все тесты одна. На медленном сервере он
        // может не уложиться в минуту, отведённую каждому тесту.
        executionTimeAllowance = 180
        if Self.spoken == nil {
            do { Self.spoken = try await SelfTest.wav(speaking: "Проверка связи, раз, два, три") } catch {
                throw XCTSkip("нет голоса для синтеза: \(error.localizedDescription)")
            }
        }
        voice = Self.spoken
        VoiceFile.url = voice
        VoiceFile.speed = 10
        SetupStatus.shared.refresh()
        settings.engineID = .tinyASR
        settings.language = "ru"
        settings.replacements = [ReplacementRule(from: "проверка", to: "Тест")]
        settings.saveHistory = true
        settings.stopsOnPause = false
        settings.keepAlive = false
        try await settle()
        history.clear()
    }

    override func tearDown() async throws {
        dictation.cancel()
        dictation.standby.stop()
        try await settle()
        KeyboardMailbox.shared?.forgetCommand()
        KeyboardMailbox.shared?.cancelRequest()
        VoiceFile.url = nil
    }

    private func wait(_ what: String, _ seconds: Double = 15, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            guard Date() < deadline else { return XCTFail("не дождались: \(what), сейчас \(dictation.state)") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private func settle() async throws { try await wait("покоя") { dictation.state == .idle } }

    /// Ждём саму фразу: за отведённое время голос на занятом сервере
    /// договорить не успевал, и распознавать было нечего.
    private func speak() async throws { try await wait("конца фразы") { VoiceFile.isSpoken } }

    private func assertHeard(_ text: String?, file: StaticString = #filePath, line: UInt = #line) {
        let text = text ?? ""
        XCTAssertTrue(text.hasPrefix("Тест связи"), "получили «\(text)»", file: file, line: line)
    }

    // MARK: - Кнопка на главной

    func testButtonGivesTextToHistoryAndClipboard() async throws {
        let copies = dictation.copies
        let clipboard = UIPasteboard.general.changeCount
        dictation.toggle()
        XCTAssertTrue(dictation.state.isRecording)
        try await speak()
        dictation.toggle()
        try await settle()
        assertHeard(dictation.lastText)
        XCTAssertEqual(history.records.map(\.text), [dictation.lastText])
        XCTAssertEqual(history.records.first?.provider, "tinyasr")
        XCTAssertEqual(dictation.copies, copies + 1)
        XCTAssertGreaterThan(UIPasteboard.general.changeCount, clipboard)
    }

    func testCancelLeavesNothing() async throws {
        dictation.toggle()
        try await speak()
        dictation.cancel()
        XCTAssertEqual(dictation.state, .idle)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertTrue(history.records.isEmpty)
    }

    /// Раньше такая запись исчезала молча.
    func testTooShortRecordingIsExplained() {
        dictation.toggle()
        dictation.toggle()
        XCTAssertEqual(dictation.state, .error(message: L("error.tooShort")))
    }

    // MARK: - Удалённое не всплывает

    func testClearedHistoryLeavesHome() async throws {
        dictation.toggle()
        try await speak()
        dictation.toggle()
        try await settle()
        XCTAssertNotNil(dictation.lastText)
        history.clear()
        XCTAssertNil(dictation.lastText, "стёртый текст остался на главной")
        XCTAssertNil(KeyboardShared.shared?.lastText)
    }

    func testWithoutHistoryKeyboardGetsNoOldText() async throws {
        KeyboardShared.shared?.lastText = "Старая фраза"
        settings.saveHistory = false
        XCTAssertNil(KeyboardShared.shared?.lastText)
        dictation.toggle()
        try await speak()
        dictation.toggle()
        try await settle()
        assertHeard(dictation.lastText)
        XCTAssertNil(KeyboardShared.shared?.lastText)
        XCTAssertTrue(history.records.isEmpty)
    }

    // MARK: - Команда «Диктовать»

    private func press() async throws -> DictationOutcome {
        try await dictation.runDictateCommand { XCTFail("DOKA на экране, открывать её незачем") }
    }

    /// Два нажатия на кнопку действия: Быстрая команда получает текст, и он же
    /// ждёт клавиатуру.
    func testCommandGivesTextToShortcutAndKeyboard() async throws {
        guard case .started(stopsItself: false) = try await press() else { return XCTFail("запись не началась") }
        XCTAssertEqual(KeyboardMailbox.shared?.takeCommand(), .recording)
        try await speak()
        guard case .finished(let text) = try await press() else { return XCTFail("запись не закончилась") }
        assertHeard(text)

        // Человек коснулся глобуса.
        var keyboard = KeyboardSession()
        let phase = try XCTUnwrap(KeyboardMailbox.shared?.takeCommand())
        XCTAssertEqual(keyboard.handle(.command(phase)), .insert(try XCTUnwrap(text)))
        XCTAssertNil(KeyboardMailbox.shared?.takeCommand(), "текст отдаётся один раз")
    }

    func testCommandStopsItselfAfterPause() async throws {
        settings.stopsOnPause = true
        guard case .started(stopsItself: true) = try await press() else { return XCTFail("запись не началась") }
        // Второго нажатия нет: фраза, потом три секунды тишины.
        assertHeard(await dictation.awaitText(hasTime: false))
    }

    // MARK: - Клавиатура

    func testKeyboardRequestIsAnsweredThroughMailbox() async throws {
        let mailbox = try XCTUnwrap(KeyboardMailbox.shared)
        let clipboard = UIPasteboard.general.changeCount
        try mailbox.placeRequest()
        KeyboardChannel.post(KeyboardChannel.requestName)
        try await wait("записи") { dictation.state.isRecording }
        try await speak()
        KeyboardChannel.post(KeyboardChannel.stopName)
        var reply: KeyboardMailbox.Reply?
        try await wait("ответа") {
            reply = mailbox.takeReply()
            return reply != nil
        }
        guard case .text(let text) = reply else { return XCTFail("пришло \(String(describing: reply))") }
        assertHeard(text)
        XCTAssertEqual(UIPasteboard.general.changeCount, clipboard, "буфер пользователя клавиатура не трогает")
    }

    /// О неудаче клавиатура узнаёт сама, без ответа она ждала бы впустую.
    func testKeyboardLearnsAboutFailure() async throws {
        let mailbox = try XCTUnwrap(KeyboardMailbox.shared)
        let request = try mailbox.placeRequest()
        dictation.startRecording(origin: .keyboard(request: request))
        dictation.finishRecording()
        XCTAssertEqual(mailbox.takeReply(), .failure(L("error.tooShort")))
    }

    // MARK: - Дежурство и плеер

    func testStandbyTurnedOffMidwayKeepsRecording() async throws {
        dictation.standby.resume()
        XCTAssertTrue(dictation.standby.isActive)
        dictation.toggle()
        dictation.standby.stop()
        try await speak()
        XCTAssertTrue(dictation.state.isRecording)
        dictation.toggle()
        try await settle()
        assertHeard(dictation.lastText)
    }

    /// Плеер отобрал бы у записи микрофон.
    func testPlayerKeepsSilentDuringDictation() async throws {
        let player = RecordingPlayer.shared
        let id = UUID()
        defer { player.stop() }
        dictation.toggle()
        player.toggle(url: voice, recordID: id)
        XCTAssertFalse(player.isPlaying)
        XCTAssertTrue(dictation.state.isRecording)
        try await speak()
        dictation.toggle()
        try await settle()
        assertHeard(dictation.lastText)
        player.toggle(url: voice, recordID: id)
        XCTAssertTrue(player.isPlaying)
    }
}
