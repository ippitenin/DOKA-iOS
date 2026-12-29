import AppIntents

/// Кто на самом деле пишет и распознаёт. Команды собраны и в виджет, но
/// выполняет их iOS всегда в процессе приложения, оно и назначает исполнителя.
@MainActor
protocol DictationCommands: AnyObject {
    /// Нет записи: начать. Идёт: закончить и дождаться текста. `openApp`
    /// выводит DOKA на экран, если из фона микрофон не дали.
    func runDictateCommand(openApp: () async throws -> Void) async throws
    func stopCommand() async
    func cancelCommand() async
    func endStandbyCommand()
}

@MainActor
enum DictationCommandCenter {
    static weak var commands: (any DictationCommands)?
}

/// «Диктовать»: кнопка действия, Пункт управления, Ярлыки, Siri и остров.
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
    func perform() async throws -> some IntentResult {
        try await DictationCommandCenter.commands?.runDictateCommand {
            try await continueInForeground(alwaysConfirm: false)
        }
        return .result()
    }
}

/// Кнопки острова. В Ярлыках их не видно, там хватает «Диктовать».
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
        await DictationCommandCenter.commands?.cancelCommand()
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
