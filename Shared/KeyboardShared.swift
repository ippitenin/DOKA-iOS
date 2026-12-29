import Foundation

/// Что клавиатуре надо знать о приложении заранее: дежурит ли оно, последняя
/// диктовка и пара настроек. Пишет приложение, клавиатура только читает.
struct KeyboardShared {
    private enum Key {
        static let standbyUntil = "standbyUntil"
        static let lastText = "lastText"
        static let haptics = "haptics"
        static let smartSpacing = "smartSpacing"
    }

    let defaults: UserDefaults

    static let shared = KeyboardMailbox.group.flatMap(UserDefaults.init(suiteName:)).map(KeyboardShared.init)

    /// До какого времени DOKA дежурит. Прошедшее время не считается.
    var standbyUntil: Date? {
        get { (defaults.object(forKey: Key.standbyUntil) as? Date).flatMap { $0 > Date() ? $0 : nil } }
        nonmutating set { defaults.set(newValue, forKey: Key.standbyUntil) }
    }

    /// Услышит ли DOKA просьбу. Если iOS выгрузила её без предупреждения, срок
    /// ещё идёт, а отвечать некому: `silent` это срок, на котором она смолчала.
    func isAwake(silent: Date?) -> Bool {
        guard let until = standbyUntil else { return false }
        return until != silent
    }

    /// Вставляется только по нажатию на кнопку.
    var lastText: String? {
        get { defaults.string(forKey: Key.lastText).flatMap { $0.isEmpty ? nil : $0 } }
        nonmutating set { defaults.set(newValue, forKey: Key.lastText) }
    }

    var haptics: Bool {
        get { defaults.object(forKey: Key.haptics) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Key.haptics) }
    }

    var smartSpacing: Bool {
        get { defaults.object(forKey: Key.smartSpacing) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Key.smartSpacing) }
    }
}

/// Стык новой диктовки с тем, что уже есть в поле.
enum KeyboardText {
    /// Ставит пробел, если иначе слова слиплись бы: перед курсором буква, цифра
    /// или знак конца фразы, а диктовка начинается со слова.
    static func joined(_ text: String, after context: String?) -> String {
        guard let last = context?.last, let first = text.first else { return text }
        let startsWord = first.isLetter || first.isNumber || "«\"(„“".contains(first)
        let needsSpace = !last.isWhitespace && !"«(„“[{/@#".contains(last)
        return startsWord && needsSpace ? " " + text : text
    }
}
