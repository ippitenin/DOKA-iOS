import UIKit

/// Команда «Диктовать»: кнопка действия, Пункт управления, остров, Siri.
extension DictationController: DictationCommands {
    /// iOS даёт команде около полуминуты, потом обрывает. Опоздавший текст
    /// останется в истории и у клавиатуры.
    private static let patience: Duration = .seconds(25)

    func runDictateCommand(openApp: () async throws -> Void) async throws -> DictationOutcome {
        DebugLog.write("команда «Диктовать», состояние: \(state), на экране: \(isOnScreen)")
        switch state {
        case .recording, .transcribing: return .finished(await stopCommand())
        case .idle, .error:
            try await startByCommand(openApp: openApp)
            return .started(stopsItself: state.isRecording && settings.stopsOnPause)
        }
    }

    func noteShortcutRun() { SetupStatus.shared.noteShortcutRun() }

    func awaitText(hasTime: Bool) async -> String? {
        guard state.isBusy else { return delivered }
        return await result.wait(limit: hasTime ? nil : Self.patience)
    }

    @discardableResult
    func stopCommand() async -> String? {
        finishRecording()
        let text = await awaitText(hasTime: false)
        DebugLog.write("команда отдаёт текст, знаков: \(text?.count ?? 0)")
        return text
    }

    func cancelCommand() { cancel() }

    func endStandbyCommand() { setStandby(false) }

    private func startByCommand(openApp: () async throws -> Void) async throws {
        // Приложение могло только что запуститься, движок ещё не поднят.
        await engine.prepare()
        // Без острова iOS записи из фона не даст, а про микрофон спросить
        // можно только на экране.
        if !isOnScreen, !island.isAllowed || !SetupStatus.shared.microphoneGranted { try await openApp() }
        guard await SetupStatus.shared.requestMicrophone() else {
            return fail(L("microphone.denied.title"), origin: .command)
        }
        // Пока ждали, запись могло начать второе нажатие.
        guard !state.isBusy else { return }
        startByCommand()
        guard case .error = state, !isOnScreen else { return }
        DebugLog.write("из фона запись не началась, открываем DOKA")
        try await openApp()
        // После неудачи в фоне движок отпустили.
        await engine.prepare()
        guard !state.isBusy else { return }
        startByCommand()
    }

    private func startByCommand() {
        // Остров раньше микрофона: в фоне iOS проверяет, что он показан.
        if !isOnScreen { island.show(.recording(since: Date())) }
        // Микрофон уже разрешён командой, заодно возвращаем дежурство.
        if !standby.isActive { resumeStandbyIfWanted() }
        startRecording(origin: .command)
    }

    /// Диктовка кончилась, а итог ещё должен повисеть на острове. Без дежурства
    /// iOS усыпила бы приложение, и он застыл бы там.
    func keepAwakeForOutcome() {
        guard !standby.isActive else { return }
        let background = BackgroundTime("outcome")
        Task {
            await errorDismissTask?.value
            await island.waitForOutcome()
            background.end()
        }
    }
}
