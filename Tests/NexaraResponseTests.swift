import XCTest
@testable import DOKA

/// Разбор ответов Nexara: сама расшифровка и ответ о задаче. Ошибка разбора
/// выглядит как «сервер сломался», хотя ответ пришёл верный.
final class NexaraResponseTests: XCTestCase {

    private func data(_ json: String) -> Data { Data(json.utf8) }

    private let verboseJSON = """
    {
      "text": "Привет мир. Как дела?",
      "language": "russian",
      "duration": 4.5,
      "segments": [
        {"start": 0.0, "end": 2.0, "text": "Привет мир."},
        {"start": 2.0, "end": 4.5, "text": "Как дела?"}
      ],
      "words": [
        {"word": "Привет", "start": 0.0, "end": 0.8},
        {"word": "мир.", "start": 0.8, "end": 2.0},
        {"word": "Как", "start": 2.0, "end": 2.6},
        {"word": "дела?", "start": 2.6, "end": 4.5}
      ]
    }
    """

    // MARK: - Расшифровка

    func testDecodesFlatVerboseJSON() throws {
        let result = try NexaraResponse.transcript(data(verboseJSON))
        XCTAssertEqual(result.fullText, "Привет мир. Как дела?")
        XCTAssertEqual(result.language, "russian")
        XCTAssertEqual(result.duration ?? 0, 4.5, accuracy: 0.001)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.words.count, 4)
    }

    func testSegmentsCarryTimestamps() throws {
        let result = try NexaraResponse.transcript(data(verboseJSON))
        XCTAssertEqual(result.segments.first?.start ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(result.segments.first?.end ?? -1, 2, accuracy: 0.001)
        XCTAssertEqual(result.segments.first?.text, "Привет мир.")
    }

    /// Диаризация кладёт speaker прямо в сегменты — тот же декодер, одна структура.
    func testDecodesSpeakersFromDiarization() throws {
        let json = """
        {"text": "Раз. Два.", "segments": [
          {"start": 0, "end": 1, "text": "Раз.", "speaker": "speaker_0"},
          {"start": 1, "end": 2, "text": "Два.", "speaker": "speaker_1"}]}
        """
        let result = try NexaraResponse.transcript(data(json))
        XCTAssertEqual(result.segments.map(\.speaker), ["speaker_0", "speaker_1"])
        XCTAssertTrue(result.hasSpeakers)
    }

    /// Деградация: сервер вернул текст без сегментов — результат всё равно
    /// пригоден, просто без тайм-кодов.
    func testDecodesResponseWithoutSegments() throws {
        let result = try NexaraResponse.transcript(data(#"{"text": "только текст"}"#))
        XCTAssertEqual(result.fullText, "только текст")
        XCTAssertTrue(result.segments.isEmpty)
    }

    func testInvalidJSONThrows() {
        XCTAssertThrowsError(try NexaraResponse.transcript(data("не json вовсе")))
    }

    // MARK: - Детализация

    /// Фрагменты режутся на телефоне, ответ сервера при этом остаётся целым.
    func testDetailSplitsLongFragment() throws {
        let words = (0..<60).map {
            "{\"word\": \"слово\($0)\", \"start\": \(Double($0)), \"end\": \(Double($0) + 0.9)}"
        }.joined(separator: ",")
        let json = """
        {"text": "долгая речь", "duration": 60,
         "segments": [{"start": 0, "end": 60, "text": "долгая речь"}],
         "words": [\(words)]}
        """
        let server = try NexaraResponse.transcript(data(json))
        let fine = server.withDetail(.fine)
        XCTAssertEqual(server.segments.count, 1)
        XCTAssertGreaterThan(fine.segments.count, 1)
        XCTAssertEqual(fine.rawSegments.count, 1, "rawSegments всегда хранят серверный вариант")
    }

    // MARK: - Задача

    func testJobInProgress() throws {
        let poll = try NexaraResponse.jobStatus(data(#"{"job_id": "abc", "status": "in_progress"}"#))
        XCTAssertEqual(poll, .inProgress)
    }

    func testJobCompleteCarriesResult() throws {
        let json = """
        {"job_id": "abc", "status": "complete", "result": \(verboseJSON)}
        """
        let poll = try NexaraResponse.jobStatus(data(json))
        guard case let .complete(result) = poll else {
            return XCTFail("ожидался complete, получено \(poll)")
        }
        XCTAssertEqual(result.fullText, "Привет мир. Как дела?")
    }

    func testJobErrorCarriesMessage() throws {
        let poll = try NexaraResponse.jobStatus(data(#"{"job_id": "abc", "status": "error", "error": "файл повреждён"}"#))
        XCTAssertEqual(poll, .failed("файл повреждён"))
    }

    /// Форма поля error не документирована — объект тоже должен дать сообщение.
    func testJobErrorAsObject() throws {
        let poll = try NexaraResponse.jobStatus(data(#"{"status": "error", "error": {"detail": "нет квоты"}}"#))
        guard case let .failed(message) = poll else {
            return XCTFail("ожидался failed, получено \(poll)")
        }
        XCTAssertTrue(message.contains("нет квоты"))
    }

    func testJobCompleteWithoutResultThrows() {
        XCTAssertThrowsError(try NexaraResponse.jobStatus(data(#"{"job_id": "abc", "status": "complete"}"#)))
    }

    func testUnknownStatusThrows() {
        XCTAssertThrowsError(try NexaraResponse.jobStatus(data(#"{"job_id": "abc", "status": "нечто новое"}"#)))
    }

    func testStatusWithoutStatusFieldThrows() {
        XCTAssertThrowsError(try NexaraResponse.jobStatus(data(#"{"job_id": "abc"}"#)))
    }
}
