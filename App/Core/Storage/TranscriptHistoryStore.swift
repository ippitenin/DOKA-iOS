import Foundation

/// Компактная форма результата транскрибации для диска: без производного
/// `segments` — отображаемая нарезка восстанавливается `withDetail` при
/// открытии записи, хранить её значит удваивать JSON.
struct StoredTranscript: Codable, Equatable {
    let fullText: String
    let language: String?
    let duration: Double?
    let rawSegments: [TranscriptSegment]
    let words: [TranscriptWord]
    let llmOutput: String?

    init(_ result: TranscriptResult) {
        fullText = result.fullText
        language = result.language
        duration = result.duration
        rawSegments = result.rawSegments
        words = result.words
        llmOutput = result.llmOutput
    }

    /// Спикеры в порядке появления.
    var speakers: [String]? {
        var seen: [String] = []
        for case let speaker? in rawSegments.map(\.speaker) where !seen.contains(speaker) { seen.append(speaker) }
        return seen.isEmpty ? nil : seen
    }

    /// Результат с нарезкой под запрошенную детализацию — тем же путём
    /// `withDetail`, что и живой ответ сервера.
    func toResult(detail: TimestampDetail) -> TranscriptResult {
        TranscriptResult(fullText: fullText, language: language, duration: duration,
                         segments: rawSegments, rawSegments: rawSegments, words: words,
                         llmOutput: llmOutput).withDetail(detail)
    }
}

/// Запись библиотеки без самого текста: текст лежит в своём файле и читается,
/// когда запись открывают. Запись со статусом `inProgress` и `jobID` — ещё и
/// точка восстановления задачи Nexara после перезапуска приложения.
struct FileTranscriptRecord: Codable, Identifiable, Equatable {
    enum Status: Codable, Equatable {
        case inProgress
        case done
        case error(String)       // локализованный текст для показа
        case cancelled           // только из старых журналов
    }

    let id: UUID
    let fileName: String
    let date: Date               // момент постановки; от него же дедлайн 12 ч
    var status: Status
    /// Текст внутри журнала. Так писали первые сборки, при загрузке он
    /// переезжает в свой файл.
    var result: StoredTranscript?
    let provider: String
    var language: String?
    var duration: Double?
    var jobID: String?           // задача Nexara; у расшифровки на iPhone её нет

    // Появились вместе с библиотекой, у старых записей их нет.
    /// Имя, которое дал человек.
    var title: String?
    /// Спикеры в порядке появления, как их назвал сервер.
    var speakers: [String]?
    /// Имена, которые дал человек, по серверным.
    var speakerNames: [String: String]?
    var audioFileName: String?

    static let localProvider = "tinyasr"

    /// Своё имя, иначе имя файла без расширения.
    var displayTitle: String {
        if let title, !title.isEmpty { return title }
        let name = (fileName as NSString).deletingPathExtension
        return name.isEmpty ? fileName : name
    }

    var isLocal: Bool { provider == Self.localProvider }
    var isVideo: Bool { Self.isVideo(fileName) }

    func speakerName(_ raw: String) -> String {
        speakerNames?[raw] ?? SpeakerName.displayName(for: raw)
    }

    static func isVideo(_ fileName: String) -> Bool {
        ["mp4", "mov", "m4v", "avi", "mkv"].contains((fileName as NSString).pathExtension.lowercased())
    }
}

/// Библиотека расшифровок. От `HistoryStore` диктовки отделена намеренно:
/// файлы и диктовка друг о друге не знают.
///
/// `transcripts.json` хранит список, `transcripts/<id>.json` текст каждой
/// записи. В одном файле переименование переписывало бы мегабайты слов.
@MainActor
final class TranscriptHistoryStore: ObservableObject {
    static let shared: TranscriptHistoryStore = {
        let store = TranscriptHistoryStore(folder: AppDataFolder.currentURL)
        AudioStore.files.pruneOrphans(keeping: Set(store.records.compactMap(\.audioFileName)))
        return store
    }()

    static let fileName = "transcripts.json"

    /// Срок жизни результата async-задачи на сервере Nexara: после него
    /// добирать нечего (результат удалён безвозвратно).
    static let serverResultLifetime: TimeInterval = 12 * 3_600

    @Published private(set) var records: [FileTranscriptRecord] = []

    private let fileURL: URL
    private let bodies: URL
    /// Задачи добора результатов после перезапуска, по id записи —
    /// удаление записи отменяет её опрос.
    private var recoveryTasks: [UUID: Task<Void, Never>] = [:]

    /// Второй вызов принял бы идущую расшифровку за прерванную.
    private var hasResumed = false

    init(folder: URL) {
        fileURL = folder.appendingPathComponent(Self.fileName)
        bodies = folder.appendingPathComponent("transcripts", isDirectory: true)
        try? FileManager.default.createDirectory(at: bodies, withIntermediateDirectories: true)
        load()
    }

    func record(_ id: UUID) -> FileTranscriptRecord? { records.first { $0.id == id } }

    // MARK: - Жизненный цикл записи

    @discardableResult
    func addPending(fileName: String, provider: String) -> UUID {
        let record = FileTranscriptRecord(id: UUID(), fileName: fileName, date: Date(),
                                          status: .inProgress, provider: provider)
        records.insert(record, at: 0)
        save()
        return record.id
    }

    /// job_id персистится сразу после сабмита: если приложение умрёт во время
    /// опроса, задача доберётся на следующем старте.
    func setJobID(_ id: UUID, jobID: String) {
        update(id) { $0.jobID = jobID }
    }

    /// Сначала текст на диск, потом «готово» в списке: готовая запись без
    /// текста появиться не может.
    func markDone(_ id: UUID, result: TranscriptResult, audioFileName: String? = nil) async {
        let stored = StoredTranscript(result)
        let url = bodyURL(id)
        let written = await Task.detached(priority: .userInitiated) { Self.write(stored, to: url) }.value
        guard record(id) != nil else {      // удалили, пока писали
            try? FileManager.default.removeItem(at: url)
            if let audioFileName { AudioStore.files.removeFile(named: audioFileName) }
            return
        }
        guard written else { return markError(id, message: L("files.error.save")) }
        update(id) {
            $0.status = .done
            $0.language = result.language
            $0.duration = result.duration ?? result.rawSegments.last?.end
            $0.speakers = stored.speakers
            $0.audioFileName = audioFileName
        }
    }

    func markError(_ id: UUID, message: String) {
        update(id) { $0.status = .error(message) }
    }

    /// Запись уходит вместе с текстом и звуком.
    func delete(_ id: UUID) {
        recoveryTasks[id]?.cancel()
        recoveryTasks[id] = nil
        if let audio = record(id)?.audioFileName { AudioStore.files.removeFile(named: audio) }
        try? FileManager.default.removeItem(at: bodyURL(id))
        records.removeAll { $0.id == id }
        save()
    }

    // MARK: - Содержимое и правки

    func transcript(_ id: UUID) async -> StoredTranscript? {
        let url = bodyURL(id)
        return await Task.detached(priority: .userInitiated) {
            (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(StoredTranscript.self, from: $0) }
        }.value
    }

    func audioURL(_ id: UUID) -> URL? {
        record(id)?.audioFileName.flatMap(AudioStore.files.url(forFileName:))
    }

    /// Пустое имя возвращает имя файла.
    func rename(_ id: UUID, to title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        update(id) { $0.title = title.isEmpty ? nil : title }
    }

    /// Пустое имя возвращает «Спикер N».
    func renameSpeaker(_ raw: String, in id: UUID, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        update(id) {
            var names = $0.speakerNames ?? [:]
            names[raw] = name.isEmpty ? nil : name
            $0.speakerNames = names.isEmpty ? nil : names
        }
    }

    // MARK: - Восстановление после перезапуска

    /// Добор незавершённых задач; один вызов на старте (`DOKAApp`).
    /// Sync-записи без jobID безнадёжны — запрос умер вместе с процессом;
    /// async-задачи старше 12 ч истекли на сервере; остальные опрашиваются
    /// в фоне, результат попадает только в стор (фаза контроллера остаётся
    /// idle — пользователь открывает запись из списка).
    func resumePendingJobs() {
        guard !hasResumed else { return }
        hasResumed = true
        let pending = records.filter { $0.status == .inProgress }
        guard !pending.isEmpty else { return }

        // Безнадёжные записи гасим сразу, без сети и Keychain.
        let now = Date()
        var recoverable: [(id: UUID, jobID: String, deadline: Date)] = []
        for record in pending {
            guard let jobID = record.jobID else {
                markError(record.id, message: L("transcribe.async.interrupted"))
                continue
            }
            let deadline = record.date.addingTimeInterval(Self.serverResultLifetime)
            guard now < deadline else {
                markError(record.id, message: L("transcribe.async.jobNotFound"))
                continue
            }
            recoverable.append((record.id, jobID, deadline))
        }
        guard !recoverable.isEmpty,
              let endpoint = TranscriptionProvider.builtin.endpoint else { return }
        // Credentials всегда builtin, а не текущего сервиса: незавершённая
        // async-задача — нексаровская, даже если пользователь уже
        // переключился на кастомный пресет.
        let config = ProviderConfig(endpoint: endpoint,
                                    model: TranscriptionProvider.builtin.defaultModel)

        Task { [weak self] in
            // Ключ читается лениво и ВНЕ главного потока: Keychain может
            // показать диалог подтверждения (например, после пересборки
            // с новой подписью), и синхронное чтение в пути запуска
            // заморозило бы всё приложение до ответа пользователя.
            let apiKey = await Task.detached { KeychainHelper.getAPIKey(for: .builtin) }.value
            guard let self, !Task.isCancelled else { return }
            guard let apiKey else {
                for item in recoverable {
                    self.markError(item.id, message: L("error.noAPIKey"))
                }
                return
            }
            var startDelay: TimeInterval = 0
            for item in recoverable {
                let delay = startDelay
                startDelay += 0.5   // стаггер стартов: лимит Nexara — 10 запросов/с
                self.recoveryTasks[item.id] = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(delay))
                    guard !Task.isCancelled else { return }
                    do {
                        // Детализация не важна: в StoredTranscript уходят только
                        // rawSegments/words, нарезка выполняется при открытии.
                        let result = try await FileTranscriptionClient().waitForResult(
                            jobID: item.jobID, apiKey: apiKey, config: config,
                            detail: .server, deadline: item.deadline)
                        guard !Task.isCancelled else { return }
                        await self?.markDone(item.id, result: result)
                    } catch {
                        guard !Task.isCancelled else { return }
                        let message = (error as? LocalizedError)?.errorDescription
                            ?? error.localizedDescription
                        self?.markError(item.id, message: message)
                    }
                    self?.recoveryTasks[item.id] = nil
                }
            }
        }
    }

    // MARK: - Служебное

    /// Точечное изменение записи; no-op, если записи уже нет (пользователь
    /// удалил её, пока задача завершалась).
    private func update(_ id: UUID, _ mutate: (inout FileTranscriptRecord) -> Void) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        mutate(&records[index])
        save()
    }

    private func bodyURL(_ id: UUID) -> URL { bodies.appendingPathComponent("\(id.uuidString).json") }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        guard var decoded = try? JSONDecoder().decode([FileTranscriptRecord].self, from: data) else {
            // Нечитаемый журнал откладываем, иначе первая же запись его сотрёт.
            let broken = fileURL.deletingPathExtension().appendingPathExtension("broken.json")
            try? FileManager.default.removeItem(at: broken)
            try? FileManager.default.moveItem(at: fileURL, to: broken)
            return
        }
        var moved = false
        for index in decoded.indices {
            guard let stored = decoded[index].result, Self.write(stored, to: bodyURL(decoded[index].id)) else { continue }
            decoded[index].speakers = stored.speakers
            decoded[index].result = nil
            moved = true
        }
        records = decoded
        if moved { save() }
    }

    private func save() { _ = Self.write(records, to: fileURL) }

    nonisolated private static func write(_ value: some Encodable, to url: URL) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}
