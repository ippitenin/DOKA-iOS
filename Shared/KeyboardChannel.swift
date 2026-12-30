import Foundation

/// Сигналы «клавиатура ↔ приложение» — Darwin-уведомления: межпроцессные и
/// мгновенные, но без содержимого. Тексты и номера просьб лежат в
/// `KeyboardMailbox`. Спящее приложение сигнал не разбудит, поэтому диктовка с
/// клавиатуры работает, пока DOKA дежурит (`StandbyController`).
enum KeyboardChannel {

    /// Клавиатура просит начать диктовку.
    static let requestName = "com.pitenin.doka.dictation.request"
    /// Клавиатура просит остановить запись и распознать.
    static let stopName = "com.pitenin.doka.dictation.stop"
    /// Клавиатура отменяет запись, текст не нужен.
    static let cancelName = "com.pitenin.doka.dictation.cancel"
    /// Приложение подтверждает: запись пошла.
    static let startedName = "com.pitenin.doka.dictation.started"
    /// Приложение сообщает: в ящике ответ, текст или причина неудачи.
    static let repliedName = "com.pitenin.doka.dictation.replied"

    /// Диктовка по команде «Диктовать» началась, распознаётся или закончилась.
    static let commandName = "com.pitenin.doka.command"

    /// Дежурство началось, продлилось или закончилось. Открытая клавиатура сразу
    /// меняет «Диктовать» на «Включить DOKA» и обратно.
    static let standbyName = "com.pitenin.doka.standby"

    /// Клавиатура впервые открылась с полным доступом.
    static let readyName = "com.pitenin.doka.keyboard.ready"

    /// Этот адрес клавиатура открывает, когда DOKA не дежурит. Срабатывает
    /// только `Link`: открыть его кодом iOS расширению не даёт.
    static let wakeURL = URL(string: "doka://standby")!

    private static var handlers: [String: () -> Void] = [:]

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(name as CFString),
            nil, nil, true
        )
    }

    /// Слушает последний, кто подписался. Клавиатура в одном процессе создаётся
    /// заново при каждом показе, и без проверки один сигнал срабатывал бы
    /// столько раз, сколько её открывали.
    static func observe(_ name: String, handler: @escaping () -> Void) {
        guard handlers.updateValue(handler, forKey: name) == nil else { return }
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            nil,
            { _, _, name, _, _ in
                guard let raw = name?.rawValue as String? else { return }
                DispatchQueue.main.async { KeyboardChannel.fire(raw) }
            },
            name as CFString,
            nil,
            .deliverImmediately
        )
    }

    private static func fire(_ name: String) {
        handlers[name]?()
    }
}
