import Foundation
import SwiftUI

/// Языки транскрипции. Перенесено из macOS-версии как есть.
struct TranscriptionLanguage: Identifiable, Equatable {
    let id: String      // ISO-639-1 код или "auto"
    let title: String

    static let all: [TranscriptionLanguage] = [
        .init(id: "auto", title: L("lang.auto")),
        .init(id: "ru", title: L("lang.ru")),
        .init(id: "en", title: L("lang.en")),
        .init(id: "uk", title: L("lang.uk")),
        .init(id: "kk", title: L("lang.kk")),
        .init(id: "de", title: L("lang.de")),
        .init(id: "fr", title: L("lang.fr")),
        .init(id: "es", title: L("lang.es")),
        .init(id: "it", title: L("lang.it")),
        .init(id: "pt", title: L("lang.pt")),
        .init(id: "zh", title: L("lang.zh")),
        .init(id: "ja", title: L("lang.ja")),
        .init(id: "tr", title: L("lang.tr"))
    ]
}

/// Настройки iOS-версии. Написано заново, а не скопировано: у macOS-варианта
/// половина полей про Dock, автозапуск, кнопки мыши и стили плавающей панели —
/// на телефоне этого нет. Форма та же: обёртка над UserDefaults с @Published.
@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    private enum Keys {
        static let engineID = "engineID"
        static let language = "language"
        static let replacements = "replacements"
        static let systemDictionaryEnabled = "systemDictionaryEnabled"
        static let silenceRemoval = "silenceRemoval"
        static let soundsEnabled = "soundsEnabled"
        static let hapticsEnabled = "hapticsEnabled"
        static let systemReplacements = "systemReplacements"
        static let systemDictionaryVersion = "systemDictionaryVersion"
        static let systemDictionaryRemoved = "systemDictionaryRemoved"
        static let smartSpacing = "smartSpacing"
        static let saveAudio = "saveAudio"
        static let audioRetention = "audioRetention"
        static let typingSpeedWPM = "typingSpeedWPM"
        static let keepAlive = "keepAlive"
        static let stopsOnPause = "stopsOnPause"
        static let saveHistory = "saveHistory"
    }

    private let defaults: UserDefaults

    /// Активный движок распознавания.
    @Published var engineID: SpeechEngineID {
        didSet { defaults.set(engineID.rawValue, forKey: Keys.engineID) }
    }

    /// Язык распознавания: "auto" или код ISO-639-1.
    @Published var language: String {
        didSet { defaults.set(language, forKey: Keys.language) }
    }

    /// Словарь автозамен, применяется к готовому тексту.
    @Published var replacements: [ReplacementRule] {
        didSet { save(replacements, forKey: Keys.replacements) }
    }

    /// Встроенный список общих замен: «фигма» → Figma.
    @Published var systemDictionaryEnabled: Bool {
        didSet { defaults.set(systemDictionaryEnabled, forKey: Keys.systemDictionaryEnabled) }
    }

    /// Рабочая копия системного словаря. Её правит пользователь, а новая версия
    /// встроенного списка только добавляет записи (`SystemDictionary.merge`).
    @Published var systemReplacements: [ReplacementRule] {
        didSet { save(systemReplacements, forKey: Keys.systemReplacements) }
    }

    /// Удалённые встроенные записи: новая версия списка их не вернёт.
    private var systemDictionaryRemoved: Set<UUID> {
        didSet { defaults.set(systemDictionaryRemoved.map(\.uuidString).sorted(), forKey: Keys.systemDictionaryRemoved) }
    }

    func removeSystemRules(_ ids: Set<UUID>) {
        systemReplacements.removeAll { ids.contains($0.id) }
        systemDictionaryRemoved.formUnion(ids)
    }

    /// «Вернуть исходный словарь».
    func resetSystemDictionary() {
        let bundled = SystemDictionary.bundled()
        systemDictionaryRemoved = []
        systemReplacements = bundled.rules
        defaults.set(bundled.version, forKey: Keys.systemDictionaryVersion)
    }

    /// Всё, что применяется к тексту: личные правила и системные под ними.
    var activeReplacements: [ReplacementRule] {
        SystemDictionary.active(user: replacements, system: systemReplacements,
                                systemEnabled: systemDictionaryEnabled)
    }

    @Published var silenceRemoval: Bool {
        didSet { defaults.set(silenceRemoval, forKey: Keys.silenceRemoval) }
    }

    @Published var soundsEnabled: Bool {
        didSet { defaults.set(soundsEnabled, forKey: Keys.soundsEnabled) }
    }

    /// Отдача под пальцем. Раньше выключалась вместе со звуками.
    @Published var hapticsEnabled: Bool {
        didSet {
            defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled)
            Haptics.isEnabled = hapticsEnabled
            KeyboardShared.shared?.haptics = hapticsEnabled
        }
    }

    /// Пробел между двумя диктовками подряд, ставит его клавиатура.
    @Published var smartSpacing: Bool {
        didSet {
            defaults.set(smartSpacing, forKey: Keys.smartSpacing)
            KeyboardShared.shared?.smartSpacing = smartSpacing
        }
    }

    /// Хранить звук диктовок, чтобы переслушать их в истории.
    @Published var saveAudio: Bool {
        didSet { defaults.set(saveAudio, forKey: Keys.saveAudio) }
    }

    @Published var audioRetention: AudioRetention {
        didSet { defaults.set(audioRetention.rawValue, forKey: Keys.audioRetention) }
    }

    /// Скорость печати из теста на дашборде, слов в минуту. 0: теста не было.
    @Published var typingSpeedWPM: Double {
        didSet { defaults.set(typingSpeedWPM, forKey: Keys.typingSpeedWPM) }
    }

    @Published var saveHistory: Bool {
        didSet {
            defaults.set(saveHistory, forKey: Keys.saveHistory)
            // Клавиатуре остался бы текст, который больше не обновляется.
            if !saveHistory { KeyboardShared.shared?.lastText = nil }
        }
    }

    /// Желание дежурить для клавиатуры. Сам микрофон держит `StandbyController`.
    /// Без дежурства диктовка работает только внутри приложения — разбудить
    /// его из расширения нечем.
    @Published var keepAlive: Bool {
        didSet { defaults.set(keepAlive, forKey: Keys.keepAlive) }
    }

    /// Диктовка по команде кончается сама, когда человек замолчал. Выключено:
    /// на раздумьях посреди фразы запись обрывалась бы.
    @Published var stopsOnPause: Bool {
        didSet { defaults.set(stopsOnPause, forKey: Keys.stopsOnPause) }
    }

    init(defaults: UserDefaults? = nil) {
        #if DEBUG
        let defaults = defaults ?? Demo.defaults ?? .standard
        #else
        let defaults = defaults ?? .standard
        #endif
        self.defaults = defaults
        // tinyasr по умолчанию: единственный движок, который понимает русский
        // сразу после установки, без сети, ключа и загрузок.
        engineID = defaults.string(forKey: Keys.engineID).flatMap(SpeechEngineID.init) ?? .tinyASR
        language = defaults.string(forKey: Keys.language) ?? "auto"
        systemDictionaryEnabled = defaults.object(forKey: Keys.systemDictionaryEnabled) as? Bool ?? true
        silenceRemoval = defaults.object(forKey: Keys.silenceRemoval) as? Bool ?? true
        soundsEnabled = defaults.object(forKey: Keys.soundsEnabled) as? Bool ?? true
        smartSpacing = defaults.object(forKey: Keys.smartSpacing) as? Bool ?? true
        saveAudio = defaults.bool(forKey: Keys.saveAudio)
        audioRetention = defaults.string(forKey: Keys.audioRetention).flatMap(AudioRetention.init) ?? .forever
        typingSpeedWPM = defaults.double(forKey: Keys.typingSpeedWPM)
        let removed = Set((defaults.stringArray(forKey: Keys.systemDictionaryRemoved) ?? []).compactMap(UUID.init(uuidString:)))
        systemDictionaryRemoved = removed
        let bundled = SystemDictionary.bundled()
        if let data = defaults.data(forKey: Keys.systemReplacements),
           let stored = try? JSONDecoder().decode([ReplacementRule].self, from: data) {
            let isStale = bundled.version > defaults.integer(forKey: Keys.systemDictionaryVersion)
            systemReplacements = isStale
                ? SystemDictionary.merge(stored: stored, bundled: bundled.rules, removed: removed) : stored
        } else {
            systemReplacements = bundled.rules
        }
        hapticsEnabled = defaults.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        saveHistory = defaults.object(forKey: Keys.saveHistory) as? Bool ?? true
        keepAlive = defaults.bool(forKey: Keys.keepAlive)
        stopsOnPause = defaults.bool(forKey: Keys.stopsOnPause)
        if let data = defaults.data(forKey: Keys.replacements),
           let rules = try? JSONDecoder().decode([ReplacementRule].self, from: data) {
            replacements = rules
        } else {
            replacements = []
        }
        Haptics.isEnabled = hapticsEnabled
        KeyboardShared.shared?.haptics = hapticsEnabled
        KeyboardShared.shared?.smartSpacing = smartSpacing
        // didSet внутри init не срабатывает.
        save(systemReplacements, forKey: Keys.systemReplacements)
        defaults.set(bundled.version, forKey: Keys.systemDictionaryVersion)
        #if DEBUG
        if Demo.data != nil {
            replacements = Demo.rules
            typingSpeedWPM = Demo.data == "many" ? 46 : 0
        }
        importReplacements()
        #endif
    }

    #if DEBUG
    /// Перенос личных правил с Mac: файл `Documents/import-dictionary.json`
    /// (содержимое настройки `replacements`) кладёт `devicectl`. Правила с
    /// тем же шаблоном не дублируются, файл после переноса удаляется.
    private func importReplacements() {
        let url = URL.documentsDirectory.appendingPathComponent("import-dictionary.json")
        guard let data = try? Data(contentsOf: url),
              let rules = try? JSONDecoder().decode([ReplacementRule].self, from: data) else { return }
        let known = Set(replacements.map { SystemDictionary.key($0.from) })
        replacements += rules.filter { !known.contains(SystemDictionary.key($0.from)) }
        // didSet внутри init не срабатывает.
        defaults.set(try? JSONEncoder().encode(replacements), forKey: Keys.replacements)
        try? FileManager.default.removeItem(at: url)
        DebugLog.write("словарь перенесён, личных правил: \(replacements.count)")
    }
    #endif

    private func save(_ rules: [ReplacementRule], forKey key: String) {
        guard let data = try? JSONEncoder().encode(rules) else { return }
        defaults.set(data, forKey: key)
    }

    // MARK: - Сетевой сервис

    /// Историческое имя аккаунта: то же, что в macOS-версии.
    var keychainAccount: String { "nexara-api-key" }

    var apiKey: String? {
        KeychainHelper.getAPIKey(account: keychainAccount)
    }

    var providerConfig: ProviderConfig? {
        guard let endpoint = TranscriptionProvider.builtin.endpoint else { return nil }
        return ProviderConfig(endpoint: endpoint, model: TranscriptionProvider.builtin.defaultModel)
    }

    /// Язык для запроса: "auto" уходит как nil (сервер определит сам).
    var requestLanguage: String? {
        language == "auto" ? nil : language
    }
}
