#if DEBUG
import Foundation

/// Приложение с придуманными данными и нарисованной диктовкой: для снимков
/// экрана и тестов интерфейса. Включается переменными окружения, настоящих
/// записей и микрофона не касается.
///
/// - `DOKA_DEMO_DATA`: `empty`, `few` (пять диктовок за сегодня), `many`;
/// - `DOKA_DEMO_STATE`: `recording`, `transcribing`, `error` сразу при запуске,
///   `file`: на странице «Файлы» уже выбран файл, `record`: открыта первая запись,
///   `typing`: поле прямо над клавиатурой, для проверки её высоты;
/// - `DOKA_DEMO_RESULT`: `error`, если нарисованная диктовка должна сорваться;
/// - `DOKA_DEMO_KEYBOARD`: `none`, `lost`, `added`, что с клавиатурой в «Первых
///   шагах»;
/// - `DOKA_FILE`: путь к файлу, «Файлы» сразу начинают его расшифровку;
/// - `DOKA_VOICE`: путь к WAV. Данные придуманные, а диктовка настоящая, с этим
///   голосом вместо микрофона (`VoiceFile`);
/// - `DOKA_DEMO_ISLAND`: `standby`, `recording`, `transcribing`, `done`, `failed`,
///   остров с этим состоянием.
enum Demo {
    private static let environment = ProcessInfo.processInfo.environment

    static let data = environment["DOKA_DEMO_DATA"]
    /// Модульные тесты идут внутри приложения. Им нужны своя папка и свои
    /// настройки, чужую историю в симуляторе они не трогают.
    static let isUnderTest = environment["XCTestConfigurationFilePath"] != nil
    /// Папка и настройки свои, накопленное в приложении остаётся в стороне.
    static var isIsolated: Bool { data != nil || isUnderTest }
    private static let volume = data ?? (isUnderTest ? "empty" : "many")
    static let state = environment["DOKA_DEMO_STATE"]
    static let keyboard: SetupStatus.Keyboard? = switch environment["DOKA_DEMO_KEYBOARD"] {
    case "none": .missing
    case "lost": .lost
    case "added": .added
    default: nil
    }
    static let inputFile = environment["DOKA_FILE"].map(URL.init(fileURLWithPath:))
    static let fails = environment["DOKA_DEMO_RESULT"] == "error"
    static let island: DictationActivity.Phase? = switch environment["DOKA_DEMO_ISLAND"] {
    case "standby": .standby(until: Date().addingTimeInterval(3_300))
    case "recording": .recording(since: Date().addingTimeInterval(-7))
    case "transcribing": .transcribing
    case "done": .done(phrases[1], copied: true)
    case "failed": .failed(message: L("error.emptyText"))
    default: nil
    }
    /// Диктовку рисуем: ни микрофон, ни движок не нужны.
    static var isOn: Bool { (data != nil || state != nil || island != nil) && VoiceFile.url == nil }

    /// Свои настройки на каждый запуск: тест не должен оставлять после себя
    /// другой язык или выключенный словарь.
    static let defaults: UserDefaults? = {
        guard isIsolated else { return nil }
        let name = "DOKA-demo"
        UserDefaults.standard.removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name)
    }()

    private static var russian: Bool { Bundle.main.preferredLocalizations.first == "ru" }
    static var text: String { phrases[0] }

    /// Своя папка данных, собирается заново на каждый запуск.
    static let folder: URL = {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DOKA-demo", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        write(records, to: folder.appendingPathComponent("history.json"))
        write(stats, to: folder.appendingPathComponent("stats.json"))
        write(transcripts(in: folder), to: folder.appendingPathComponent("transcripts.json"))
        return folder
    }()

    private static func write(_ value: some Encodable, to url: URL) {
        try? JSONEncoder().encode(value).write(to: url)
    }

    // MARK: - Расшифровки файлов

    /// Файла нет на диске, расшифровка рисуется.
    static let file = URL(fileURLWithPath: russian ? "/Созвон с командой мобильного приложения 29 декабря.m4a"
        : "/Mobile app team call on December 29.m4a")

    /// Беседа минут на пять, слова идут ровно.
    static var transcript: StoredTranscript { conversation(speakers: 0) }

    private static func conversation(speakers: Int) -> StoredTranscript {
        var words: [TranscriptWord] = []
        var segments: [TranscriptSegment] = []
        for turn in 0..<24 {
            let text = phrases[(turn * 3 + 1) % phrases.count]
            let start = (words.last?.end ?? 0) + 0.8
            for word in text.split(separator: " ") {
                let begin = max(start, (words.last?.end ?? 0) + 0.05)
                words.append(TranscriptWord(text: String(word), start: begin, end: begin + 0.35))
            }
            segments.append(TranscriptSegment(speaker: speakers > 0 ? "speaker_\(turn % speakers)" : nil,
                                              start: start, end: words[words.count - 1].end, text: text))
        }
        let whole = TranscriptSegment(speaker: nil, start: segments[0].start, end: segments[23].end,
                                      text: segments.map(\.text).joined(separator: " "))
        return StoredTranscript(TranscriptResult(fullText: whole.text, language: "ru", duration: whole.end, segments: [],
                                                 rawSegments: speakers > 0 ? segments : [whole], words: words))
    }

    /// Тишина вместо звука: плееру хватает, тестам не мешает.
    static func audio(for id: UUID) -> String? {
        audio(for: id, in: AppDataFolder.currentURL)
    }

    private static func audio(for id: UUID, in root: URL) -> String? {
        let folder = root.appendingPathComponent("transcript-audio", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "\(id.uuidString).wav"
        let wav = WavWriter.silenceWav(duration: transcript.duration ?? 60)
        return (try? wav.write(to: folder.appendingPathComponent(name))) == nil ? nil : name
    }

    /// Текст внутри журнала, как писали первые сборки: заодно проверяется перенос.
    private static func transcripts(in root: URL) -> [FileTranscriptRecord] {
        let names = russian ? ["Интервью с пользователем, вторая встреча про мобильное приложение и клавиатуру.m4a",
                               "Лекция.mp3", "Обзор макетов.mov", "Старый созвон.m4a"]
            : ["User interview, the second session about the mobile app and the keyboard.m4a", "Lecture.mp3", "Mockup review.mov", "Old call.m4a"]
        let count = ["empty": 0, "few": 1][volume] ?? names.count
        return (0..<count).map { index in
            let stored = conversation(speakers: index == 0 ? 2 : 0)
            var record = FileTranscriptRecord(id: UUID(), fileName: names[index], date: Date().addingTimeInterval(-Double(index) * 90_000 - 600),
                                              status: .done, provider: index == 0 ? "nexara" : "tinyasr")
            if index == 3 {
                record.status = .error(L("transcribe.async.interrupted"))
            } else {
                record.result = stored
                record.duration = stored.duration
                record.audioFileName = audio(for: record.id, in: root)
            }
            return record
        }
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
        let count = ["empty": 0, "few": 5][volume] ?? 40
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
        guard volume != "empty" else { return [] }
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
        let days: [Int] = switch volume {
        case "empty": []
        case "few": [26]
        default: [640, 310, 0, 920, 480, 1180, 220, 0, 0, 760, 540, 150, 690, 1310, 60, 0, 430, 380, 870, 0, 520, 990, 270, 340, 0, 0, 710, 450, 620, 130]
        }
        for (offset, words) in days.enumerated() where words > 0 {
            let duration = Double(words) / 2.35
            let sessions = max(1, words / 52)
            snapshot.days[formatter.string(from: Date().addingTimeInterval(-Double(offset) * 86_400))] =
                StatsDayBucket(words: words, duration: duration, sessions: volume == "few" ? 5 : sessions)
            snapshot.totalWords += words
            snapshot.totalDuration += duration
            snapshot.totalSessions += volume == "few" ? 5 : sessions
        }
        snapshot.totalSpeechWords = snapshot.totalWords
        snapshot.totalSpeechDuration = snapshot.totalDuration * 0.92
        return snapshot
    }
}
#endif
