import AVFoundation
import Foundation

/// Что уже настроено для диктовки: микрофон, клавиатура, полный доступ.
/// Дежурство живёт отдельно, в `StandbyController`.
@MainActor
final class SetupStatus: ObservableObject {
    static let shared = SetupStatus()

    enum Keyboard: Equatable {
        /// Её ещё не добавляли.
        case missing
        /// Была в списке и пропала. iOS убирает её сама, когда приложение
        /// обновилось, а в Настройках «Полный доступ» ещё показан включённым.
        case lost
        case added
        /// Добавлена и хоть раз открылась с полным доступом. Спросить о нём
        /// систему нельзя, поэтому клавиатура отмечается сама.
        case ready
    }

    @Published private(set) var microphone: AVAudioApplication.recordPermission = .undetermined
    @Published private(set) var keyboard: Keyboard = .missing
    /// Когда Быстрая команда последний раз дошла до DOKA. nil: ещё ни разу.
    @Published private(set) var shortcutRan: Date?
    private static let wasAddedKey = "keyboardWasAdded"
    private static let shortcutRanKey = "shortcutRan"

    private init() {
        shortcutRan = UserDefaults.standard.object(forKey: Self.shortcutRanKey) as? Date
        KeyboardChannel.observe(KeyboardChannel.readyName) { [weak self] in self?.refresh() }
        refresh()
    }

    var microphoneGranted: Bool { microphone == .granted }
    var keyboardAdded: Bool { keyboard == .added || keyboard == .ready }
    /// Клавиатура добавлена. Полный доступ она проверяет сама и сама же о нём
    /// просит, поэтому снова предлагать настройку из-за него не нужно.
    var isComplete: Bool { microphoneGranted && keyboardAdded }

    func noteShortcutRun(at date: Date? = .now) {
        shortcutRan = date
        UserDefaults.standard.set(date, forKey: Self.shortcutRanKey)
    }

    func refresh() {
        microphone = AVAudioApplication.shared.recordPermission
        #if DEBUG
        if Demo.isOn || VoiceFile.url != nil { microphone = .granted }
        #endif
        let isAdded = Self.isKeyboardAdded(Bundle.main.bundleIdentifier ?? "",
                                           enabled: UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? [])
        let mailbox = KeyboardMailbox.shared
        // Отметку о полном доступе прошлые сборки ставили, а этой ещё нет.
        let wasAdded = UserDefaults.standard.bool(forKey: Self.wasAddedKey) || mailbox?.isKeyboardReady == true
        keyboard = Self.keyboard(isAdded: isAdded, isReady: mailbox?.isKeyboardReady == true, wasAdded: wasAdded)
        if isAdded || wasAdded { UserDefaults.standard.set(true, forKey: Self.wasAddedKey) }
        if keyboard == .lost { mailbox?.forgetKeyboard() }
        #if DEBUG
        // Снимкам нужны все виды карточки.
        if let demo = Demo.keyboard { keyboard = demo }
        #endif
        DebugLog.write("микрофон разрешён: \(microphoneGranted), клавиатура: \(keyboard)")
    }

    nonisolated static func keyboard(isAdded: Bool, isReady: Bool, wasAdded: Bool) -> Keyboard {
        guard isAdded else { return wasAdded ? .lost : .missing }
        return isReady ? .ready : .added
    }

    /// Системный список включённых клавиатур хранит идентификаторы расширений.
    nonisolated static func isKeyboardAdded(_ app: String, enabled: [String]) -> Bool {
        enabled.contains { $0 == "\(app).keyboard" }
    }

    /// Запрос доступа. Второй раз система окна не покажет, тогда путь один:
    /// в Настройки.
    func requestMicrophone() async -> Bool {
        if microphone == .undetermined { _ = await AVAudioApplication.requestRecordPermission() }
        refresh()
        return microphoneGranted
    }
}
