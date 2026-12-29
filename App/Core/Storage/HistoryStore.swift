import Foundation

/// Одна запись истории транскрипций.
///
/// Поля после `language` — опциональные: добавлены позже ради карточек/инспектора/плеера.
/// Старый `history.json` без них декодируется штатно (Optional → синтезированный
/// `decodeIfPresent`), новые записи их заполняют. Поля `id/text/date/duration/language`
/// трогать нельзя — их читает бэкфилл `StatsStore`.
struct TranscriptionRecord: Codable, Identifiable, Hashable {
    let id: UUID
    let text: String
    let date: Date
    let duration: TimeInterval
    let language: String
    // Метаданные новых записей (у старых — nil, UI деградирует мягко):
    let speechDuration: TimeInterval?
    let model: String?
    let provider: String?          // SettingsStore.Provider.rawValue
    let microphone: String?
    let transcriptionTime: TimeInterval?   // latency распознавания, сек
    let audioFileName: String?     // "<id>.m4a" в AudioStore, либо nil
}

extension TranscriptionRecord {
    /// URL существующего файла аудио записи, либо nil (файла нет/не сохранялся).
    var audioURL: URL? { audioFileName.flatMap { AudioStore.shared.url(forFileName: $0) } }
}

/// История транскрипций: JSON-файл в Application Support, максимум 200 записей.
@MainActor
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()
    private static let limit = 200

    @Published private(set) var records: [TranscriptionRecord] = []
    /// Тексты удалены и нигде больше не должны всплыть. nil: удалено всё.
    var onForget: ((_ texts: Set<String>?) -> Void)?

    private let journal: JSONFile

    init(folder: URL = AppDataFolder.currentURL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        journal = JSONFile(url: folder.appendingPathComponent("history.json"))
        load()
    }

    var lastText: String? { records.first?.text }

    /// Добавляет запись. `id` передаётся снаружи, когда заранее закодировано аудио
    /// (имя файла детерминировано от id); иначе генерируется. Доп. поля — с дефолтами,
    /// поэтому старые вызовы `add(text:duration:language:)` продолжают работать.
    @discardableResult
    func add(id: UUID = UUID(), text: String, duration: TimeInterval, language: String,
             speechDuration: TimeInterval? = nil, model: String? = nil,
             provider: String? = nil, microphone: String? = nil,
             transcriptionTime: TimeInterval? = nil, audioFileName: String? = nil) -> UUID {
        let record = TranscriptionRecord(
            id: id, text: text, date: Date(), duration: duration, language: language,
            speechDuration: speechDuration, model: model, provider: provider,
            microphone: microphone, transcriptionTime: transcriptionTime, audioFileName: audioFileName
        )
        records.insert(record, at: 0)
        if records.count > Self.limit {
            // Вытесняемые за лимит записи — заодно убираем их аудио с диска.
            let droppedNames = records[Self.limit...].compactMap(\.audioFileName)
            records.removeLast(records.count - Self.limit)
            if !droppedNames.isEmpty { AudioStore.shared.removeFiles(named: droppedNames) }
        }
        save()
        return id
    }

    func delete(_ record: TranscriptionRecord) {
        forget([record.text])
        records.removeAll { $0.id == record.id }
        if let name = record.audioFileName { AudioStore.shared.removeFile(named: name) }
        save()
    }

    /// Пакетное удаление (мультивыбор): один проход, одно сохранение.
    func delete(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        forget(Set(records.filter { ids.contains($0.id) }.map(\.text)))
        let names = records.filter { ids.contains($0.id) }.compactMap(\.audioFileName)
        records.removeAll { ids.contains($0.id) }
        if !names.isEmpty { AudioStore.shared.removeFiles(named: names) }
        save()
    }

    /// Удалённая диктовка не должна всплыть ни на главной, ни в клавиатуре на
    /// кнопке «Последняя».
    private func forget(_ texts: Set<String>?) {
        onForget?(texts)
        guard let last = KeyboardShared.shared?.lastText, texts?.contains(last) ?? true else { return }
        KeyboardShared.shared?.lastText = nil
    }

    func clear() {
        forget(nil)
        let names = records.compactMap(\.audioFileName)
        records.removeAll()
        if !names.isEmpty { AudioStore.shared.removeFiles(named: names) }
        save()
    }

    /// Удаляет аудиофайлы записей старше срока хранения. Тексты записей остаются —
    /// UI деградирует мягко (`AudioStore.url(forFileName:)` проверяет наличие файла).
    func pruneAudio(olderThan days: Int) {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        let names = records.filter { $0.date < cutoff }.compactMap(\.audioFileName)
        if !names.isEmpty { AudioStore.shared.removeFiles(named: names) }
    }

    private func load() {
        guard let decoded = journal.read([TranscriptionRecord].self) else { return }
        records = decoded
        guard !journal.hasBrokenCopy else { return }
        // Подчистить аудио, осиротевшее после крашей между кодированием и сохранением json.
        let keep = Set(decoded.compactMap(\.audioFileName))
        Task.detached { AudioStore.shared.pruneOrphans(keeping: keep) }
    }

    private func save() { journal.write(records) }
}
