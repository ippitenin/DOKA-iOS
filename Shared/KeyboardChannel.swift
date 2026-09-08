import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Канал «клавиатура ↔ приложение» для бесплатного аккаунта разработчика.
///
/// App Group недоступен, поэтому сигналы идут Darwin-уведомлениями (они
/// межпроцессные и entitlement не требуют), а текст — через общий буфер обмена.
/// Спайк подтвердил: связка работает и системного запроса на вставку не вызывает.
/// Ограничение оттуда же: разбудить приложение из клавиатуры нечем — `openURL`
/// в расширении на iOS 26 не запускает процесс. Значит приложение должно уже
/// висеть в фоне (режим дежурства с активной аудиосессией).
enum KeyboardChannel {

    /// Клавиатура просит начать диктовку.
    static let requestName = "com.pitenin.doka.dictation.request"
    /// Клавиатура просит остановить запись и распознать.
    static let stopName = "com.pitenin.doka.dictation.stop"
    /// Приложение сообщает: текст готов и лежит в буфере.
    static let doneName = "com.pitenin.doka.dictation.done"
    /// Приложение сообщает об ошибке.
    static let failedName = "com.pitenin.doka.dictation.failed"

    /// Сколько ждать содержимое буфера после сигнала: система отдаёт его
    /// другому процессу не мгновенно. По спайку хватает первой же повторной
    /// попытки (~120 мс), запас взят с большим коэффициентом.
    static let pasteboardPollInterval: TimeInterval = 0.12
    static let pasteboardPollAttempts = 12

    private static var handlers: [String: () -> Void] = [:]

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(name as CFString),
            nil, nil, true
        )
    }

    static func observe(_ name: String, handler: @escaping () -> Void) {
        handlers[name] = handler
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
