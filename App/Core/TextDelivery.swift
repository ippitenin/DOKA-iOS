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

/// Куда уходит распознанный текст. Единственная точка, где расходятся режимы
/// работы: диктовка внутри приложения, по команде и с клавиатуры. Весь
/// остальной автомат у них общий.
@MainActor
enum TextDelivery {
    /// Диктовка в приложении и по команде кладёт текст в буфер обмена, диктовка
    /// с клавиатуры в ящик, буфер пользователя она не трогает. Текст команды
    /// ждёт ещё и клавиатуру DOKA. Отвечает, лёг ли текст в буфер обмена.
    @discardableResult
    static func deliver(_ text: String, origin: DictationOrigin) -> Bool {
        switch origin {
        case .inApp:
            return copy(text)
        case .command:
            tellKeyboard(.text(text))
            Task {
                try? await Task.sleep(for: .seconds(KeyboardMailbox.textLifetime + 1))
                KeyboardMailbox.shared?.forgetStaleCommand()
            }
            return copy(text)
        case .keyboard(let request):
            reply(.text(text), to: request)
            return false
        }
    }

    /// Клавиатура не видит, что делает приложение, и о каждом состоянии узнаёт
    /// отсюда. Зовёт это `DictationController.transition`, один на всех.
    static func report(_ state: DictationController.State, origin: DictationOrigin) {
        switch (state, origin) {
        case (.idle, _), (_, .inApp), (.transcribing, .keyboard): break
        case (.recording, .command): tellKeyboard(.recording)
        case (.recording, .keyboard): KeyboardChannel.post(KeyboardChannel.startedName)
        case (.transcribing, .command): tellKeyboard(.transcribing)
        case (.error(let reason), _): reportFailure(reason, origin: origin)
        }
    }

    /// Неудачи, у которых своего состояния нет: отмена, «занято», «стоп» без
    /// записи. Без ответа клавиатура ждала бы до истечения времени.
    static func reportFailure(_ reason: String, origin: DictationOrigin) {
        switch origin {
        case .inApp: break
        case .command: tellKeyboard(.failure(reason))
        case .keyboard(let request): reply(.failure(reason), to: request)
        }
    }

    private static func tellKeyboard(_ phase: KeyboardMailbox.CommandPhase) {
        do { try KeyboardMailbox.shared?.placeCommand(phase) } catch {
            DebugLog.write("состояние команды не записалось: \(error as NSError)")
        }
        KeyboardChannel.post(KeyboardChannel.commandName)
    }

    private static func reply(_ reply: KeyboardMailbox.Reply, to request: UUID?) {
        if let request {
            do { try KeyboardMailbox.shared?.reply(to: request, with: reply) } catch {
                DebugLog.write("ответ не записался: \(error as NSError)")
            }
        }
        KeyboardChannel.post(KeyboardChannel.repliedName)
    }

    // MARK: - Буфер обмена

    /// Текст, который iOS не приняла: ждёт выхода DOKA на экран.
    private static var retry: ClipboardRetry?

    /// ЛОВУШКА: пока на экране другое приложение, iOS молча выбрасывает запись
    /// в буфер. Поэтому сверяемся со счётчиком, а текст команды отдаём ещё и
    /// Быстрой команде: она копирует его сама (`DictateIntent`).
    private static func copy(_ text: String) -> Bool {
        let board = UIPasteboard.general
        let before = board.changeCount
        write(text)
        let accepted = board.changeCount != before && board.hasStrings
        DebugLog.write("буфер обмена принял текст: \(accepted), счётчик \(before) → \(board.changeCount)")
        retry = accepted ? nil : ClipboardRetry(text: text, date: Date(), changeCount: board.changeCount)
        return accepted
    }

    /// DOKA вышла на экран: теперь буфер ей доступен.
    static func retryCopy() {
        guard let retry else { return }
        self.retry = nil
        let isWanted = retry.isWanted(now: Date(), changeCount: UIPasteboard.general.changeCount)
        DebugLog.write("повтор записи в буфер: \(isWanted), счётчик \(retry.changeCount) → \(UIPasteboard.general.changeCount)")
        if isWanted { write(retry.text) }
    }

    private static func write(_ text: String) {
        UIPasteboard.general.setItems(
            [["public.utf8-plain-text": text]],
            options: [.expirationDate: Date().addingTimeInterval(300)]
        )
    }
}

/// Стоит ли повторить запись в буфер обмена. Только пока текст свежий и после
/// него ничего не копировали: чужое DOKA не затирает.
struct ClipboardRetry: Equatable {
    static let lifetime: TimeInterval = 120

    let text: String
    let date: Date
    /// Счётчик буфера сразу после неудачной записи.
    let changeCount: Int

    func isWanted(now: Date, changeCount: Int) -> Bool {
        changeCount == self.changeCount && now.timeIntervalSince(date) <= Self.lifetime
    }
}
