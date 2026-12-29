import XCTest
@testable import DOKA

/// Настоящее распознавание моделью из приложения. tinyasr считает на
/// процессоре, поэтому, в отличие от CoreML-моделей, работает и в симуляторе.
@MainActor
final class TinyASREngineTests: XCTestCase {
    private var files: [URL] = []

    override func tearDown() async throws {
        files.forEach { try? FileManager.default.removeItem(at: $0) }
        files = []
    }

    private func speech(_ phrase: String) async throws -> URL {
        let url: URL
        do { url = try await SelfTest.wav(speaking: phrase) } catch {
            throw XCTSkip("нет голоса для синтеза: \(error.localizedDescription)")
        }
        files.append(url)
        return url
    }

    private func silence(seconds: Int) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("doka-test-\(UUID().uuidString).wav")
        let writer = try WavWriter(url: url)
        writer.append(Data(count: seconds * WavWriter.bytesPerSecond))
        try writer.finalize()
        files.append(url)
        return url
    }

    func testIsReadyWithoutDownload() {
        XCTAssertEqual(TinyASREngine().readiness, .ready)
    }

    func testRecognizesRussianPhrase() async throws {
        let output = try await TinyASREngine().transcribe(wavURL: speech("Проверка связи, раз, два, три"), language: "ru")
        XCTAssertTrue(output.text.lowercased().contains("проверка связи"), output.text)
        XCTAssertEqual(output.detectedLanguage, "ru")
        XCTAssertEqual(output.providerTag, "tinyasr")
    }

    func testAutoLanguagePicksRussian() async throws {
        let output = try await TinyASREngine().transcribe(
            wavURL: speech("Напомни мне завтра позвонить в банк по поводу карты"), language: nil)
        XCTAssertEqual(output.detectedLanguage, "ru")
        XCTAssertTrue(output.text.lowercased().contains("завтра позвонить"), output.text)
    }

    func testWorksAgainAfterRelease() async throws {
        let engine = TinyASREngine()
        let url = try await speech("Проверка связи, раз, два, три")
        let first = try await engine.transcribe(wavURL: url, language: "ru")
        engine.release()
        let second = try await engine.transcribe(wavURL: url, language: "ru")
        XCTAssertEqual(first.text, second.text)
    }

    func testSilenceIsEmptyResult() async throws {
        do {
            let output = try await TinyASREngine().transcribe(wavURL: silence(seconds: 3), language: "ru")
            XCTFail("на тишине появился текст: \(output.text)")
        } catch EngineError.emptyResult {}
    }

    func testForeignLanguageIsExplained() async throws {
        do {
            _ = try await TinyASREngine().transcribe(wavURL: silence(seconds: 1), language: "de")
            XCTFail("немецкий модель не знает")
        } catch EngineError.notReady(.unsupported(let reason)) {
            XCTAssertEqual(reason, L("error.tinyasrLanguage"))
        }
    }

    func testCancelledTaskThrowsCancellation() async throws {
        let engine = TinyASREngine()
        let url = try silence(seconds: 60)
        let task = Task { try await engine.transcribe(wavURL: url, language: "ru") }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("отменённая задача вернула результат")
        } catch is CancellationError {}
    }

    // MARK: - Файл

    func testFileGivesWordsWithTime() async throws {
        let url = try await speech("Проверка связи, раз, два, три")
        let speech = try await TinyASREngine().transcribeFile(wavURL: url, language: "ru") { _ in }
        XCTAssertEqual(speech.language, "ru")
        XCTAssertTrue(TinyASRText.transcript(speech, duration: 3).fullText.lowercased().contains("проверка связи"))
        XCTAssertEqual(speech.words.map(\.start), speech.words.map(\.start).sorted())
        XCTAssertGreaterThan(try XCTUnwrap(speech.words.last).end, 0.5)
    }

    func testSilentFileIsEmptyResult() async throws {
        do {
            _ = try await TinyASREngine().transcribeFile(wavURL: silence(seconds: 90), language: nil) { _ in }
            XCTFail("на тишине появились слова")
        } catch EngineError.emptyResult {}
    }

    /// Фраза шестьдесят раз подряд, с паузой в секунду.
    private func longFile(of phrase: URL) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("doka-test-\(UUID().uuidString).wav")
        files.append(url)
        let writer = try WavWriter(url: url)
        let pcm = try Data(contentsOf: phrase).dropFirst(44)
        for _ in 0..<60 { writer.append(pcm + Data(count: WavWriter.bytesPerSecond)) }
        try writer.finalize()
        return url
    }

    /// Отмена настоящей расшифровки: файл остаётся выбранным, в библиотеке и на
    /// диске ничего.
    func testCancelledFileLeavesNothing() async throws {
        let model = FileTranscriptionModel.shared
        let store = TranscriptHistoryStore.shared
        let before = store.records.map(\.id)
        model.choose(try longFile(of: try await speech("Проверка связи, раз, два, три")))
        model.start()
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline, model.runningID == nil || model.phase == .running(0) { try await Task.sleep(for: .milliseconds(5)) }
        let id = try XCTUnwrap(model.runningID)
        XCTAssertTrue(model.isRunning)
        model.cancel()
        XCTAssertEqual(model.phase, .picked)
        XCTAssertEqual(store.records.map(\.id), before)
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(model.phase, .picked, "отменённая расшифровка вернулась")
        XCTAssertNil(AudioStore.files.url(forFileName: AudioStore.fileName(for: id)))
        model.clear()
    }

    /// Диктовка посреди файла ждёт один кусок и файл не портит.
    func testDictationGoesAheadOfFile() async throws {
        let phrase = try await speech("Проверка связи, раз, два, три")
        let long = try longFile(of: phrase)
        let engine = TinyASREngine()
        try await engine.prepare()
        let model = try XCTUnwrap(engine.modelIdentity)
        let started = expectation(description: "файл пошёл")
        started.assertForOverFulfill = false
        var fileIsDone = false
        let file = Task {
            defer { fileIsDone = true }
            return try await engine.transcribeFile(wavURL: long, language: "ru") { _ in started.fulfill() }
        }
        await fulfillment(of: [started], timeout: 30)
        // DOKA свернули и вернулись: модель у файла и у диктовки одна.
        engine.release()
        let dictation = try await engine.transcribe(wavURL: phrase, language: "ru")
        XCTAssertFalse(fileIsDone, "диктовка ждала весь файл")
        XCTAssertEqual(engine.modelIdentity, model, "загрузилась вторая копия модели")
        XCTAssertTrue(dictation.text.lowercased().contains("проверка связи"), dictation.text)
        let heard = try await file.value.words.filter { $0.text.lowercased().hasPrefix("провер") }.count
        XCTAssertGreaterThan(heard, 50, "диктовка испортила файл")
    }

    func testEngineGetsOriginalRecording() {
        // Обрезка тишины ломает шёпот и короткие фразы: у tinyasr свой детектор речи.
        XCTAssertFalse(TinyASREngine().wantsSilenceRemoval)
        XCTAssertTrue(WhisperKitEngine().wantsSilenceRemoval)
    }

    func testIsFirstChoiceForFallback() {
        XCTAssertEqual(SpeechEngineID.allCases.first, .tinyASR)
    }
}
