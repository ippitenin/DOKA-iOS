import UIKit

/// DOKA открыли кнопкой «Включить DOKA» из клавиатуры.
enum KeyboardWake: Equatable {
    case none
    /// Приложение выходит на экран, микрофон ещё не включился.
    case waiting
    /// Дежурство идёт, можно возвращаться туда, где писали.
    case ready
}

/// Просьбы клавиатуры и дежурство, пока она может понадобиться.
extension DictationController {
    func followStandby() {
        // Процесс только запустился, прежний срок уже неправда.
        KeyboardShared.shared?.standbyUntil = nil
        KeyboardMailbox.shared?.forgetCommand()
        standby.onChange = { [weak self] until in
            KeyboardShared.shared?.standbyUntil = until
            KeyboardChannel.post(KeyboardChannel.standbyName)
            guard let self else { return }
            self.island.update(state: self.state, standbyUntil: until)
        }
        // Дежурство кончилось в фоне — модель в памяти больше не нужна.
        standby.onEnd = {
            if UIApplication.shared.applicationState == .background { SpeechEngineFactory.releaseAll() }
        }
    }

    /// Сигналы долетают, только пока приложение не спит.
    func listenToKeyboard() {
        KeyboardChannel.observe(KeyboardChannel.requestName) { [weak self] in
            let request = KeyboardMailbox.shared?.freshRequest()
            DebugLog.write("пришла просьба начать, свежая: \(request != nil)")
            // Просроченная просьба дошла при пробуждении: клавиатура её уже
            // не ждёт, а запись без спроса включаться не должна.
            guard let request else { return }
            self?.startRecording(origin: .keyboard(request: request))
        }
        KeyboardChannel.observe(KeyboardChannel.stopName) { [weak self] in
            guard let self else { return }
            DebugLog.write("пришёл стоп, запись идёт: \(self.state.isRecording)")
            switch self.state {
            case .recording: self.finishRecording()
            case .transcribing: break
            case .idle, .error:
                // Записи нет, а клавиатура ждёт текста.
                TextDelivery.reportFailure(L("error.recordingStartFailed"),
                                           origin: .keyboard(request: KeyboardMailbox.shared?.pendingRequest))
            }
        }
        KeyboardChannel.observe(KeyboardChannel.cancelName) { [weak self] in
            guard let self, self.origin != .inApp else { return }
            DebugLog.write("клавиатура отменила диктовку")
            self.cancel()
        }
    }

    /// Пришли из клавиатуры включить дежурство. Микрофон включит выход на
    /// экран: пока идёт открытие, iOS его ещё не даёт. Обещать «включено» можно,
    /// только когда он правда включился.
    func wakeForKeyboard() {
        // Адрес может открыть и чужая страница, а кнопка есть только в клавиатуре.
        guard SetupStatus.shared.keyboardAdded else { return }
        settings.keepAlive = true
        wake = .waiting
        Task {
            for _ in 0..<50 where !standby.isActive {
                if UIApplication.shared.applicationState == .active { standby.resume() }
                if standby.isActive || SetupStatus.shared.microphone == .denied { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard standby.isActive else {
                wake = .none
                if !state.isBusy { fail(L("microphone.denied.title"), origin: .inApp) }
                return
            }
            wake = .ready
            try? await Task.sleep(for: .seconds(8))
            wake = .none
        }
    }
}
