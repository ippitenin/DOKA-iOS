import Foundation
import UIKit

/// Куда уходит распознанный текст. Единственная точка, где расходятся два
/// режима работы: диктовка внутри приложения и диктовка, запущенная клавиатурой.
/// Весь остальной автомат у них общий.
enum DictationOrigin: Equatable {
    case inApp
    case keyboard
}

@MainActor
enum TextDelivery {
    /// Кладёт текст в буфер и, если диктовку просила клавиатура, сигналит ей.
    static func deliver(_ text: String, origin: DictationOrigin) {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText: text]],
            options: [.expirationDate: Date().addingTimeInterval(300)]
        )
        if origin == .keyboard {
            KeyboardChannel.post(KeyboardChannel.doneName)
        }
    }

    static func reportFailure(origin: DictationOrigin) {
        guard origin == .keyboard else { return }
        KeyboardChannel.post(KeyboardChannel.failedName)
    }

    private enum UTType {
        static let utf8PlainText = "public.utf8-plain-text"
    }
}
