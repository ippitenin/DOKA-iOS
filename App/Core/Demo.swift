#if DEBUG
import Foundation

/// Приложение с придуманными данными и нарисованной диктовкой: для снимков
/// экрана и тестов интерфейса. Включается переменными окружения, настоящих
/// записей и микрофона не касается.
///
/// - `DOKA_DEMO_DATA`: `empty`, `few` (пять диктовок за сегодня), `many`;
/// - `DOKA_DEMO_STATE`: `recording`, `transcribing`, `error` сразу при запуске;
/// - `DOKA_DEMO_RESULT`: `error`, если нарисованная диктовка должна сорваться.
enum Demo {
    private static let environment = ProcessInfo.processInfo.environment

    static let data = environment["DOKA_DEMO_DATA"]
    static let state = environment["DOKA_DEMO_STATE"]
    static let fails = environment["DOKA_DEMO_RESULT"] == "error"
    static var isOn: Bool { data != nil || state != nil }

    private static var russian: Bool { Bundle.main.preferredLocalizations.first == "ru" }
    static var text: String { phrases[0] }

    /// Своя папка данных, собирается заново на каждый запуск.
    static let folder: URL = {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DOKA-demo", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        write(records, to: folder.appendingPathComponent("history.json"))
        write(stats, to: folder.appendingPathComponent("stats.json"))
        return folder
    }()

    private static func write(_ value: some Encodable, to url: URL) {
        try? JSONEncoder().encode(value).write(to: url)
    }

    // MARK: - Диктовки

    private static let phrases: [String] = russian ? [
        "Отправь мне ссылку на Figma в Telegram.",
        "Привет! Макеты готовы. Посмотри, пожалуйста, до созвона, особенно второй экран: там поменялась навигация и появились новые состояния кнопок.",
        "Перенеси встречу на четверг и предупреди команду.",
        "Да, договорились.",
        "Мне нравится эта идея, let's do it tomorrow.",
        "Купить молоко, хлеб и немного яблок.",
        "Записал три мысли для статьи: как выбрать тему, как собрать примеры и чем закончить.",
        "Созвон в одиннадцать, пришлю ссылку за пять минут."
    ] : [
        "Send me the Figma link in Telegram.",
        "Hi! The mockups are ready. Please take a look before the call, especially the second screen: the navigation has changed and the buttons have new states.",
        "Move the meeting to Thursday and let the team know.",
        "Yes, deal.",
        "I like this idea, let's do it tomorrow.",
        "Buy milk, bread and some apples.",
        "Three thoughts for the article: how to pick a topic, how to collect examples and how to finish.",
        "The call is at eleven, I'll send the link five minutes before."
    ]

    private static var records: [TranscriptionRecord] {
        let count = ["empty": 0, "few": 5][data ?? "many"] ?? 40
        return (0..<count).map { index in
            let text = phrases[index % phrases.count]
            // Пять сегодняшних, дальше по три в день.
            let age: TimeInterval = index < 5 ? Double(index) * 420 + 60 : Double((index - 5) / 3 + 1) * 86_400 + Double(index % 3) * 5_400
            let duration = 1.2 + Double(text.count) / 15
            return TranscriptionRecord(id: UUID(), text: text, date: Date().addingTimeInterval(-age), duration: duration,
                                       language: "auto", speechDuration: duration * 0.85, model: "tinyasr-en-ru-uk",
                                       provider: "tinyasr", microphone: russian ? "Микрофон iPhone" : "iPhone Microphone",
                                       transcriptionTime: 0.05 + Double(index % 4) * 0.01, audioFileName: nil)
        }
    }

    static var rules: [ReplacementRule] {
        guard data != "empty" else { return [] }
        return [("фигма", "Figma"), ("эй пи ай", "API"), ("пул реквест", "pull request"), ("дока", "DOKA"),
                ("дизайн система с длинным названием", "Дизайн-система Axiom 2.0"), ("э-э", "")].enumerated().map { index, pair in
            ReplacementRule(from: pair.0, to: pair.1, enabled: index != 3)
        }
    }

    private static var stats: StatsSnapshot {
        var snapshot = StatsSnapshot()
        snapshot.seededFromHistory = true
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let days: [Int] = switch data {
        case "empty": []
        case "few": [26]
        default: [640, 310, 0, 920, 480, 1180, 220, 0, 0, 760, 540, 150, 690, 1310, 60, 0, 430, 380, 870, 0, 520, 990, 270, 340, 0, 0, 710, 450, 620, 130]
        }
        for (offset, words) in days.enumerated() where words > 0 {
            let duration = Double(words) / 2.35
            let sessions = max(1, words / 52)
            snapshot.days[formatter.string(from: Date().addingTimeInterval(-Double(offset) * 86_400))] =
                StatsDayBucket(words: words, duration: duration, sessions: data == "few" ? 5 : sessions)
            snapshot.totalWords += words
            snapshot.totalDuration += duration
            snapshot.totalSessions += data == "few" ? 5 : sessions
        }
        snapshot.totalSpeechWords = snapshot.totalWords
        snapshot.totalSpeechDuration = snapshot.totalDuration * 0.92
        return snapshot
    }
}
#endif
