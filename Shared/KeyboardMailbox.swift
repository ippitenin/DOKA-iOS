import Foundation

/// Почтовый ящик между клавиатурой и приложением: папка в общей App Group.
///
/// Darwin-уведомления несут только факт «загляни в ящик», само содержимое
/// лежит здесь. У каждой просьбы свой номер, и клавиатура берёт ответ только
/// на свою последнюю просьбу. Буфер обмена в обмене не участвует: раньше
/// клавиатура вставляла из него всё, что пользователь копировал.
struct KeyboardMailbox {
    enum Reply: Codable, Equatable {
        case text(String)
        case failure(String)
    }

    /// Просьба начать запись старше этого — от прошлой жизни: сигнал спящему
    /// приложению система отдаёт при пробуждении.
    static let requestLifetime: TimeInterval = 3
    /// Готовый текст ждёт клавиатуру минуту, потом он всплыл бы в чужой
    /// переписке. Дальше он в истории и на кнопке «Последняя».
    static let textLifetime: TimeInterval = 60

    /// Диктовка по команде «Диктовать». Клавиатура её не просила, но показывает
    /// и вставляет, если открыта или её сейчас откроют глобусом.
    enum CommandPhase: Codable, Equatable {
        case recording, transcribing
        case text(String)
        case failure(String)

        /// Дольше этого показанному верить нельзя: DOKA могли закрыть.
        var lifetime: TimeInterval {
            switch self {
            case .recording: return 600
            case .transcribing: return 30
            case .text: return KeyboardMailbox.textLifetime
            case .failure: return 5
            }
        }
    }

    private struct Request: Codable {
        let id: UUID
        let date: Date
    }

    private struct Envelope: Codable {
        let id: UUID
        let date: Date
        let reply: Reply
    }

    private struct Command: Codable {
        let date: Date
        let phase: CommandPhase
    }

    private let requestURL: URL
    private let replyURL: URL
    private let commandURL: URL
    private let readyURL: URL
    private let now: () -> Date

    init(folder: URL, now: @escaping () -> Date = Date.init) {
        requestURL = folder.appendingPathComponent("keyboard-request.json")
        replyURL = folder.appendingPathComponent("keyboard-reply.json")
        commandURL = folder.appendingPathComponent("keyboard-command.json")
        readyURL = folder.appendingPathComponent("keyboard-ready")
        self.now = now
    }

    /// Имя App Group этой сборки, у пробной оно своё.
    static let group = Bundle.main.object(forInfoDictionaryKey: "DOKAAppGroup") as? String
    /// Общая папка. nil: сборка подписана без App Group.
    static let sharedFolder = group.flatMap(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:))
    static let shared = sharedFolder.map { KeyboardMailbox(folder: $0) }

    // MARK: - Клавиатура

    /// Отметка «клавиатура открылась и папка ей доступна». Без полного доступа
    /// записать её нельзя, поэтому сам файл и есть доказательство.
    func markKeyboardReady() throws {
        guard !isKeyboardReady else { return }
        try Data().write(to: readyURL)
    }

    /// Клавиатура пропала из списка: включён ли полный доступ после
    /// возвращения, она отметит заново.
    func forgetKeyboard() { remove(readyURL) }

    var isKeyboardReady: Bool { FileManager.default.fileExists(atPath: readyURL.path) }

    /// Новая просьба. Прошлый ответ, если его не забрали, стирается.
    @discardableResult
    func placeRequest() throws -> UUID {
        remove(replyURL)
        let request = Request(id: UUID(), date: now())
        try write(request, to: requestURL)
        return request.id
    }

    /// Клавиатура больше не ждёт: опоздавший ответ никуда не вставится.
    func cancelRequest() {
        remove(requestURL)
        remove(replyURL)
    }

    /// Ответ на последнюю просьбу. Отдаётся один раз.
    func takeReply() -> Reply? {
        guard let envelope: Envelope = read(replyURL) else { return nil }
        guard now().timeIntervalSince(envelope.date) <= Self.textLifetime else {
            // Вместе с просьбой: ждать по ней больше нечего.
            cancelRequest()
            return nil
        }
        guard let request: Request = read(requestURL), request.id == envelope.id else { return nil }
        cancelRequest()
        return envelope.reply
    }

    /// Что сейчас с диктовкой по команде. Текст и причина неудачи отдаются
    /// один раз: вторая клавиатура или второе открытие их уже не получат.
    func takeCommand() -> CommandPhase? {
        guard let command: Command = read(commandURL) else { return nil }
        guard now().timeIntervalSince(command.date) <= command.phase.lifetime else {
            forgetCommand()
            return nil
        }
        switch command.phase {
        case .recording, .transcribing: break
        case .text, .failure: forgetCommand()
        }
        return command.phase
    }

    // MARK: - Приложение

    func placeCommand(_ phase: CommandPhase) throws {
        try write(Command(date: now(), phase: phase), to: commandURL)
    }

    /// Команда закончилась ничем или её текст уже никому не нужен.
    func forgetCommand() { remove(commandURL) }

    /// За текстом так и не пришли: на диске ему лежать незачем.
    func forgetStaleCommand() {
        guard let command: Command = read(commandURL),
              now().timeIntervalSince(command.date) > command.phase.lifetime else { return }
        forgetCommand()
    }

    /// Номер просьбы, если клавиатура только что её положила.
    func freshRequest() -> UUID? {
        guard let request: Request = read(requestURL),
              now().timeIntervalSince(request.date) <= Self.requestLifetime else { return nil }
        return request.id
    }

    /// Номер последней просьбы, на которую клавиатура ещё ждёт ответа.
    var pendingRequest: UUID? {
        let request: Request? = read(requestURL)
        return request?.id
    }

    func reply(to id: UUID, with reply: Reply) throws {
        try write(Envelope(id: id, date: now(), reply: reply), to: replyURL)
    }

    // MARK: - Файлы

    private func write(_ value: some Encodable, to url: URL) throws {
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }

    private func read<Value: Decodable>(_ url: URL) -> Value? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
