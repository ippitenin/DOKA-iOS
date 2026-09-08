import Foundation

/// Межпроцессный канал сигналов между приложением и клавиатурой.
/// Darwin-уведомления работают без App Group — это и проверяем.
/// Передают только факт события: данных в них нет by design.
enum DarwinChannel {

    /// Клавиатура просит приложение начать диктовку.
    static let keyboardRequest = "com.pitenin.dokaspike.keyboard.request"
    /// Приложение сообщает, что результат готов и лежит в буфере.
    static let dictationDone = "com.pitenin.dokaspike.dictation.done"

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
                DispatchQueue.main.async { DarwinChannel.fire(raw) }
            },
            name as CFString,
            nil,
            .deliverImmediately
        )
    }

    fileprivate static func fire(_ name: String) {
        handlers[name]?()
    }
}
