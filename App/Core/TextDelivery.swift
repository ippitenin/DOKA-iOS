import Foundation
import UIKit

/// Кто попросил диктовку: от этого зависит, куда вернётся текст.
enum DictationOrigin: Equatable {
    case inApp
    /// Команда «Диктовать»: кнопка действия, Пункт управления, остров.
    case command
    /// Номер просьбы из `KeyboardMailbox`; nil — отладочный запуск без ящика.
    case keyboard(request: UUID?)

    var isKeyboard: Bool {
        if case .keyboard = self { return true }
        return false
    }
}

/// Куда уходит распознанный текст. Единственная точка, где расходятся два
/// режима работы: диктовка внутри приложения и диктовка, запущенная клавиатурой.
/// Весь остальной автомат у них общий.
@MainActor
enum TextDelivery {
    /// Диктовка в приложении и по команде кладёт текст в буфер обмена, диктовка
    /// с клавиатуры — в ящик, буфер пользователя она не трогает.
    static func deliver(_ text: String, origin: DictationOrigin) {
        switch origin {
        case .inApp, .command:
            UIPasteboard.general.setItems(
                [["public.utf8-plain-text": text]],
                options: [.expirationDate: Date().addingTimeInterval(300)]
            )
        case .keyboard(let request):
            reply(.text(text), to: request)
        }
    }

    static func confirmStart(origin: DictationOrigin) {
        guard origin.isKeyboard else { return }
        KeyboardChannel.post(KeyboardChannel.startedName)
    }

    /// Любой неудачный исход: клавиатура ждёт ответа и сама о нём не узнает.
    static func reportFailure(_ reason: String, origin: DictationOrigin) {
        guard case .keyboard(let request) = origin else { return }
        reply(.failure(reason), to: request)
    }

    private static func reply(_ reply: KeyboardMailbox.Reply, to request: UUID?) {
        if let request {
            do { try KeyboardMailbox.shared?.reply(to: request, with: reply) } catch {
                DebugLog.write("ответ не записался: \(error as NSError)")
            }
        }
        KeyboardChannel.post(KeyboardChannel.repliedName)
    }
}
