import XCTest
@testable import DOKA

/// Запросы к Nexara без сети: что уходит на сервер и что значит каждый ответ.
final class NexaraClientTests: XCTestCase {
    /// Сервер понарошку: запоминает запросы и отвечает заготовленным.
    private final class Server: URLProtocol {
        nonisolated(unsafe) static var answers: [(status: Int, body: String)] = []
        nonisolated(unsafe) static var requests: [(request: URLRequest, body: String)] = []

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}
        override func startLoading() {
            var body = Data()
            if let stream = request.httpBodyStream {
                stream.open()
                var buffer = [UInt8](repeating: 0, count: 4096)
                while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { body += buffer[0..<count] }
            }
            Self.requests.append((request, String(decoding: body, as: UTF8.self)))
            let answer = Self.answers.removeFirst()
            let response = HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    private var file = URL.temporaryDirectory
    private let client: NexaraClient = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Server.self]
        return NexaraClient(apiKey: "ключ", session: URLSession(configuration: configuration))
    }()

    override func setUpWithError() throws {
        Server.answers = []
        Server.requests = []
        file = URL.temporaryDirectory.appendingPathComponent("за\"пись.wav")
        try Data("звук".utf8).write(to: file)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: file) }

    private func assertThrows(_ expected: NexaraError, status: Int, _ body: String = "", line: UInt = #line) async {
        Server.answers = [(status, body)]
        do {
            _ = try await client.transcribe(wavURL: file, language: nil)
            XCTFail("ошибки не было", line: line)
        } catch {
            XCTAssertEqual(error.localizedDescription, expected.localizedDescription, line: line)
        }
    }

    func testDictationSendsFileAndReturnsText() async throws {
        Server.answers = [(200, #"{"text": "  Привет. "}"#)]
        let text = try await client.transcribe(wavURL: file, language: "ru")
        XCTAssertEqual(text, "Привет.")
        let sent = try XCTUnwrap(Server.requests.first)
        XCTAssertEqual(sent.request.url, Nexara.endpoint)
        XCTAssertEqual(sent.request.httpMethod, "POST")
        XCTAssertEqual(sent.request.value(forHTTPHeaderField: "Authorization"), "Bearer ключ")
        XCTAssertTrue(sent.body.contains("name=\"response_format\"\r\n\r\njson\r\n"))
        XCTAssertTrue(sent.body.contains("name=\"language\"\r\n\r\nru\r\n"))
        XCTAssertTrue(sent.body.contains("filename=\"за'пись.wav\"\r\nContent-Type: audio/wav\r\n\r\nзвук\r\n"))
    }

    func testEveryAnswerHasItsMeaning() async {
        await assertThrows(.invalidKey, status: 401)
        await assertThrows(.noFunds, status: 402)
        await assertThrows(.rateLimited, status: 429)
        await assertThrows(.server(500), status: 500)
        await assertThrows(.badResponse, status: 200, "не json")
        await assertThrows(.emptyText, status: 200, #"{"text": " "}"#)
    }

    func testFileBecomesJobAndResult() async throws {
        Server.answers = [(200, #"{"job_id": "42"}"#),
                          (200, #"{"status": "complete", "result": {"text": "Готово.", "segments": []}}"#)]
        let job = try await client.submit(fileURL: file, language: nil, diarize: true)
        XCTAssertEqual(job, "42")
        XCTAssertTrue(Server.requests[0].body.contains("name=\"task\"\r\n\r\ndiarize\r\n"))
        XCTAssertFalse(Server.requests[0].body.contains("name=\"language\""), "язык определит сервер")
        let result = try await client.result(of: job, deadline: .distantFuture)
        XCTAssertEqual(result.fullText, "Готово.")
        XCTAssertEqual(Server.requests[1].request.url?.absoluteString, Nexara.endpoint.absoluteString + "/async/42")
    }

    func testLostJobStopsWaiting() async {
        Server.answers = [(404, "")]
        do {
            _ = try await client.result(of: "42", deadline: .distantFuture)
            XCTFail("задачи нет, а ожидание продолжается")
        } catch { XCTAssertEqual(error.localizedDescription, NexaraError.jobNotFound.localizedDescription) }
    }
}
