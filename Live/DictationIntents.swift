import AppIntents

/// Чем кончилось нажатие на «Диктовать».
enum DictationOutcome {
    /// Запись пошла. `stopsItself`: закончится сама, когда человек замолчит.
    case started(stopsItself: Bool)
    /// Запись остановлена. Текста нет, если её отменили или не вышло.
    case finished(String?)
}

/// Кто на самом деле пишет и распознаёт. Команды собраны и в виджет, но
/// выполняет их iOS всегда в процессе приложения, оно и назначает исполнителя.
@MainActor
protocol DictationCommands: AnyObject {
    /// Нет записи: начать. Идёт: закончить и дождаться текста. `openApp`
    /// выводит DOKA на экран, если из фона микрофон не дали.
    func runDictateCommand(openApp: () async throws -> Void) async throws -> DictationOutcome
    /// Быстрая команда дошла до DOKA, справка показывает это человеку.
    func noteShortcutRun()
    /// Текст идущей диктовки. `hasTime`: iOS разрешила ждать сколько нужно.
    func awaitText(hasTime: Bool) async -> String?
    @discardableResult func stopCommand() async -> String?
    func cancelCommand()
    func endStandbyCommand()
}

@MainActor
enum DictationCommandCenter {
    static weak var commands: (any DictationCommands)?
}

/// «Диктовать» для Быстрых команд, кнопки действия и Siri. Первое нажатие
/// начинает запись, второе заканчивает и отдаёт текст, чтобы его скопировала
/// Быстрая команда: самой DOKA из фона iOS буфер обмена не даёт.
///
/// ЛОВУШКА: оба протокола обязательны. `LiveActivityIntent` разрешает показать
/// остров из фона, `AudioRecordingIntent` разрешает включить оттуда микрофон,
/// и только пока остров показан.
struct DictateIntent: AudioRecordingIntent, LiveActivityIntent {
    static let title = LocalizedStringResource("intent.dictate.title")
    static let description = IntentDescription(LocalizedStringResource("intent.dictate.description"))
    /// Пишем из фона, экран занимаем, только если иначе нельзя.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        guard let commands = DictationCommandCenter.commands else { return .result(value: nil) }
        commands.noteShortcutRun()
        let outcome = try await commands.runDictateCommand { try await continueInForeground(alwaysConfirm: false) }
        switch outcome {
        case .finished(let text): return .result(value: text)
        case .started(stopsItself: false): return .result(value: nil)
        // Второго нажатия не будет, текст ждём здесь.
        case .started(stopsItself: true): return .result(value: try await awaitText(from: commands))
        }
    }

    @MainActor
    private func awaitText(from commands: any DictationCommands) async throws -> String? {
        // Xcode 26, на котором собирает GitHub, долгих команд ещё не знает.
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            return try await performBackgroundTask {
                // Кто не сообщает о ходе дела, у того iOS время забирает.
                progress.totalUnitCount = 600
                let ticking = Task {
                    while !Task.isCancelled {
                        try await Task.sleep(for: .seconds(1))
                        progress.completedUnitCount = min(progress.completedUnitCount + 1, 599)
                    }
                }
                defer { ticking.cancel() }
                return await commands.awaitText(hasTime: true)
            }
        }
        #endif
        return await commands.awaitText(hasTime: false)
    }
}

#if compiler(>=6.4)
@available(iOS 27.0, *)
extension DictateIntent: LongRunningIntent {}
#endif

/// Та же «Диктовать» для острова и Пункта управления. Копировать за ней некому,
/// поэтому текста не ждёт и не отдаёт.
struct ToggleDictationIntent: AudioRecordingIntent, LiveActivityIntent {
    static let title = LocalizedStringResource("intent.dictate.title")
    static let isDiscoverable = false
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @MainActor
    func perform() async throws -> some IntentResult {
        _ = try await DictationCommandCenter.commands?.runDictateCommand {
            try await continueInForeground(alwaysConfirm: false)
        }
        return .result()
    }
}

/// Кнопки острова. В Быстрых командах их не видно, там хватает «Диктовать».
struct StopDictationIntent: AudioRecordingIntent, LiveActivityIntent {
    static let title = LocalizedStringResource("intent.stop.title")
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await DictationCommandCenter.commands?.stopCommand()
        return .result()
    }
}

struct CancelDictationIntent: AudioRecordingIntent, LiveActivityIntent {
    static let title = LocalizedStringResource("intent.cancel.title")
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        DictationCommandCenter.commands?.cancelCommand()
        return .result()
    }
}

/// «Выключить» на дежурстве: микрофон отпускается без захода в приложение.
struct EndStandbyIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("intent.endStandby.title")
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        DictationCommandCenter.commands?.endStandbyCommand()
        return .result()
    }
}
