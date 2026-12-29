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

    func testEngineGetsOriginalRecording() {
        // Обрезка тишины ломает шёпот и короткие фразы: у tinyasr свой детектор речи.
        XCTAssertFalse(TinyASREngine().wantsSilenceRemoval)
        XCTAssertTrue(WhisperKitEngine().wantsSilenceRemoval)
    }

    func testIsFirstChoiceForFallback() {
        XCTAssertEqual(SpeechEngineID.allCases.first, .tinyASR)
    }
}
