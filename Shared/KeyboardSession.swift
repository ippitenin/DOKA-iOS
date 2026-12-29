import Foundation

/// Диктовка глазами клавиатуры, без экрана и сигналов. Клавиатура не видит,
/// жива ли DOKA, поэтому запись показывает только после подтверждения, а
/// молчание приложения через заданное время превращает в понятное сообщение.
struct KeyboardSession: Equatable {
    enum State: Equatable {
        case idle, starting, recording, transcribing
    }

    enum Event: Equatable {
        case tap
        /// Крестик: запись выбросить.
        case cancel
        /// Приложение подтвердило: запись пошла.
        case started
        case reply(KeyboardMailbox.Reply)
        case timedOut
        /// Идёт или кончилась диктовка по команде «Диктовать». Клавиатура её не
        /// начинала, поэтому, исчезая с экрана, не останавливает.
        case command(KeyboardMailbox.CommandPhase)
        /// Клавиатуру убрали с экрана.
        case hidden
    }

    enum Command: Equatable {
        case sendRequest, sendStop, sendCancel, cancelRequest
        case insert(String)
    }

    enum Message: Equatable {
        case none, starting, recording, transcribing, inserted, cancelled
        case notResponding, noText
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var message: Message = .none
    /// Показываем чужую диктовку, начатую командой.
    private(set) var followsCommand = false

    /// Сколько ждать в текущем состоянии; nil — без ограничения.
    var timeout: TimeInterval? {
        switch state {
        case .starting: return 1.5
        case .transcribing: return 30
        case .idle, .recording: return nil
        }
    }

    mutating func handle(_ event: Event) -> Command? {
        if case .command(let phase) = event { return follow(phase) }
        if event == .hidden, followsCommand { return move(to: .idle, .none, nil) }
        switch (event, state) {
        case (.tap, .idle):
            return move(to: .starting, .starting, .sendRequest)
        case (.tap, .recording), (.hidden, .recording), (.hidden, .starting):
            return move(to: .transcribing, .transcribing, .sendStop)
        case (.cancel, .recording), (.cancel, .starting), (.cancel, .transcribing):
            return move(to: .idle, .cancelled, .sendCancel)
        case (.started, .starting), (.started, .idle):
            return move(to: .recording, .recording, nil)
        case (.reply(.text(let text)), _):
            return move(to: .idle, .inserted, .insert(text))
        case (.reply(.failure(let reason)), _):
            return move(to: .idle, .failed(reason), nil)
        case (.timedOut, .starting):
            return move(to: .idle, .notResponding, .cancelRequest)
        case (.timedOut, .transcribing):
            return move(to: .idle, .noText, .cancelRequest)
        case (.tap, _), (.cancel, _), (.started, _), (.timedOut, _), (.hidden, _), (.command, _):
            return nil
        }
    }

    private mutating func follow(_ phase: KeyboardMailbox.CommandPhase) -> Command? {
        // Своя диктовка важнее: её ответ придёт обычным путём.
        guard state == .idle || followsCommand else { return nil }
        switch phase {
        case .recording:
            _ = move(to: .recording, .recording, nil)
            followsCommand = true
            return nil
        case .transcribing:
            _ = move(to: .transcribing, .transcribing, nil)
            followsCommand = true
            return nil
        case .text(let text):
            return move(to: .idle, .inserted, .insert(text))
        case .failure(let reason):
            return move(to: .idle, .failed(reason), nil)
        }
    }

    private mutating func move(to state: State, _ message: Message, _ command: Command?) -> Command? {
        self.state = state
        self.message = message
        if state == .idle || state == .starting { followsCommand = false }
        return command
    }
}
