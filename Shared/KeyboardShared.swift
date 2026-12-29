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

    /// Срок и сигнал всегда вместе: открытая клавиатура меняет кнопку сразу.
    static func announceStandby(until: Date?) {
        shared?.standbyUntil = until
        KeyboardChannel.post(KeyboardChannel.standbyName)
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

    /// Стоит ли этот текст перед курсором. Диктовку по команде могли уже
    /// вставить из буфера обмена, второй раз она не нужна. Поле отдаёт только
    /// хвост, поэтому длинный текст сверяем по видимой части.
    static func ends(_ context: String?, with text: String) -> Bool {
        let context = (context ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !context.isEmpty, !text.isEmpty else { return false }
        return context.hasSuffix(text) || (context.count >= visibleTail && text.hasSuffix(context))
    }

    fileprivate static let visibleTail = 40
}

/// Последняя вставка. Убрать её можно, только пока поле и место курсора прежние:
/// иначе клавиатура стирала бы чужой текст с похожим концом.
struct KeyboardInsertion: Equatable {
    let text: String
    private let document: UUID
    /// Что стояло перед курсором сразу после вставки. Поле узнаёт о ней не
    /// мгновенно, поэтому запоминаем первый подходящий вид.
    private var context: String?

    init(text: String, document: UUID, context: String?) {
        self.text = text
        self.document = document
        _ = isStillThere(document: document, context: context)
    }

    /// Точно ли вставки больше нет. Пока поле не показало её ни разу, сомнение в
    /// её пользу: оно просто ещё не обновилось.
    mutating func isGone(document: UUID, context now: String?) -> Bool {
        guard document == self.document else { return true }
        let isThere = isStillThere(document: document, context: now)
        return !isThere && context != nil
    }

    /// На месте ли вставка. Поле отдаёт не весь текст, а только хвост, поэтому
    /// длинную сверяем по видимой части.
    mutating func isStillThere(document: UUID, context now: String?) -> Bool {
        guard document == self.document, let now, !now.isEmpty else { return false }
        if let context { return now == context }
        guard now.hasSuffix(text) || text.hasSuffix(now) else { return false }
        context = now
        return true
    }
}
