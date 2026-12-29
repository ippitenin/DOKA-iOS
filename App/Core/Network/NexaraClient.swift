import Foundation
import UniformTypeIdentifiers

/// Запросы к Nexara: диктовка одним ответом, файл задачей с опросом.
struct NexaraClient {
    /// Что с задачей сейчас.
    enum JobStatus: Equatable {
        case inProgress
        case complete(TranscriptResult)
        case failed(String)
    }

    let apiKey: String
    private let session: URLSession

    /// Одна на все запросы: вторая диктовка подряд идёт по готовому соединению.
    private static let shared: URLSession = {
        let configuration = URLSessionConfiguration.default
        // Файлы идут часами и весят гигабайты, минуты по умолчанию им мало.
        configuration.timeoutIntervalForRequest = 600
        configuration.timeoutIntervalForResource = 7200
        return URLSession(configuration: configuration)
    }()

    init(apiKey: String, session: URLSession = shared) {
        self.apiKey = apiKey
        self.session = session
    }

    // MARK: - Диктовка

    /// `language == nil`: сервер определит язык сам.
    func transcribe(wavURL: URL, language: String?) async throws -> String {
        let fields = Self.fields(["response_format": "json"], language: language)
        let data = try await upload(wavURL, fields: fields, to: Nexara.endpoint, timeout: 60)
        struct Response: Decodable { let text: String }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else {
            systemLog("не удалось разобрать ответ на диктовку: \(logPreview(data))")
            throw NexaraError.badResponse
        }
        let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw NexaraError.emptyText }
        return text
    }

    // MARK: - Файл

    /// Ставит задачу и сразу отвечает её номером. Файл сервер считает сам,
    /// результат хранит 12 часов.
    func submit(fileURL: URL, language: String?, diarize: Bool) async throws -> String {
        let fields = Self.fields([
            "response_format": "verbose_json",
            "task": diarize ? "diarize" : "transcribe",
            // Фрагменты приходят и так, а слова нужны, чтобы резать длинные:
            // один человек может говорить минутами.
            "timestamp_granularities[]": "word"
        ], language: language)
        let data = try await upload(fileURL, fields: fields, to: Nexara.endpoint.appendingPathComponent("async"))
        struct Response: Decodable {
            let jobID: String?
            enum CodingKeys: String, CodingKey { case jobID = "job_id" }
        }
        guard let jobID = (try? JSONDecoder().decode(Response.self, from: data))?.jobID, !jobID.isEmpty else {
            systemLog("задача без номера: \(logPreview(data))")
            throw NexaraError.badResponse
        }
        return jobID
    }

    func status(of jobID: String) async throws -> JobStatus {
        let url = Nexara.endpoint.appendingPathComponent("async").appendingPathComponent(jobID)
        let (data, response) = try await send { try await session.data(for: request(url)) }
        if response.statusCode == 404 { throw NexaraError.jobNotFound }
        try Self.check(response, data)
        return try NexaraResponse.jobStatus(data)
    }

    /// Опрос до результата. Обрыв сети и занятый сервер задачу не роняют: пауза
    /// растёт с 4 до 30 секунд и сбрасывается с первым ответом. Отмена задачи
    /// прекращает опрос.
    func result(of jobID: String, deadline: Date) async throws -> TranscriptResult {
        var pause: TimeInterval = 4
        while true {
            try Task.checkCancellation()
            guard Date() < deadline else { throw NexaraError.jobNotFound }
            do {
                switch try await status(of: jobID) {
                case .inProgress: pause = 4
                case .complete(let result): return result
                case .failed(let message): throw NexaraError.jobFailed(message)
                }
            } catch let error as NexaraError where error.isTemporary {
                pause = min(pause * 2, 30)
            }
            try await Task.sleep(for: .seconds(pause))
        }
    }

    // MARK: - Запрос

    private static func fields(_ own: KeyValuePairs<String, String>, language: String?) -> [(name: String, value: String)] {
        var fields = [(name: "model", value: Nexara.model)] + own.map { (name: $0.key, value: $0.value) }
        if let language { fields.append((name: "language", value: language)) }
        return fields
    }

    private func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func upload(_ file: URL, fields: [(name: String, value: String)], to url: URL,
                        timeout: TimeInterval? = nil) async throws -> Data {
        let boundary = "doka-\(UUID().uuidString)"
        let body: URL
        do { body = try Self.writeMultipart(file, fields: fields, boundary: boundary) } catch {
            throw NexaraError.readFailed
        }
        defer { try? FileManager.default.removeItem(at: body) }
        var request = request(url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if let timeout { request.timeoutInterval = timeout }
        let (data, response) = try await send { [request] in try await session.upload(for: request, fromFile: body) }
        try Self.check(response, data)
        return data
    }

    private func send(_ work: () async throws -> (Data, URLResponse)) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await work()
            guard let response = response as? HTTPURLResponse else { throw NexaraError.server(0) }
            return (data, response)
        } catch let error as NexaraError {
            throw error
        } catch {
            try Task.checkCancellation()
            throw NexaraError.network(error)
        }
    }

    private static func check(_ response: HTTPURLResponse, _ data: Data) throws {
        guard let error = NexaraError(status: response.statusCode) else { return }
        systemLog("Nexara ответила \(response.statusCode): \(logPreview(data))")
        throw error
    }

    /// Тело запроса во временный файл, кусками по мегабайту: в памяти файл на
    /// гигабайты не поместился бы. Удаляет его вызывающий.
    static func writeMultipart(_ file: URL, fields: [(name: String, value: String)], boundary: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("doka-upload-\(UUID().uuidString).tmp")
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw NexaraError.readFailed }
        let output = try FileHandle(forWritingTo: url)
        defer { try? output.close() }
        var head = ""
        for field in fields {
            head += "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field.name)\"\r\n\r\n\(field.value)\r\n"
        }
        head += "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safeName(file))\"\r\n"
        head += "Content-Type: \(mimeType(for: file))\r\n\r\n"
        try output.write(contentsOf: Data(head.utf8))

        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        while let chunk = try input.read(upToCount: 1_048_576), !chunk.isEmpty { try output.write(contentsOf: chunk) }
        try output.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
        return url
    }

    /// Кавычка или перевод строки в имени файла сломали бы заголовок.
    private static func safeName(_ file: URL) -> String {
        file.lastPathComponent.replacingOccurrences(of: "\"", with: "'").components(separatedBy: .newlines).joined(separator: " ")
    }

    /// Сервер принимает только типы из своего списка, а системный `UTType` часть
    /// расширений называет иначе: .wav у него `audio/vnd.wave`. Поэтому сначала
    /// таблица, система для остальных.
    private static func mimeType(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        return mimeTypes[ext] ?? UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
    }

    private static let mimeTypes = [
        "wav": "audio/wav", "mp3": "audio/mpeg", "m4a": "audio/x-m4a",
        "flac": "audio/flac", "ogg": "audio/ogg", "opus": "audio/opus",
        "aiff": "audio/aiff", "asf": "audio/asf",
        "mp4": "video/mp4", "mov": "video/quicktime",
        "avi": "video/x-msvideo", "mkv": "video/x-matroska"
    ]
}
