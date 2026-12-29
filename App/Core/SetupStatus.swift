import AVFoundation
import Foundation

/// Что уже настроено для диктовки: микрофон, клавиатура, полный доступ.
/// Дежурство живёт отдельно, в `StandbyController`.
@MainActor
final class SetupStatus: ObservableObject {
    static let shared = SetupStatus()

    @Published private(set) var microphone: AVAudioApplication.recordPermission = .undetermined
    @Published private(set) var keyboardAdded = false
    /// Клавиатура хоть раз открылась с полным доступом. Спросить об этом
    /// систему нельзя, поэтому клавиатура отмечается сама.
    @Published private(set) var keyboardReady = false

    private init() {
        KeyboardChannel.observe(KeyboardChannel.readyName) { [weak self] in self?.refresh() }
        refresh()
    }

    var microphoneGranted: Bool { microphone == .granted }
    /// Клавиатура добавлена. Полный доступ она проверяет сама и сама же о нём
    /// просит, поэтому снова предлагать настройку из-за него не нужно.
    var isComplete: Bool { microphoneGranted && keyboardAdded }

    func refresh() {
        microphone = AVAudioApplication.shared.recordPermission
        #if DEBUG
        if Demo.isOn { microphone = .granted }
        #endif
        keyboardAdded = Self.isKeyboardAdded(Bundle.main.bundleIdentifier ?? "",
                                             enabled: UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? [])
        #if DEBUG
        // Снимкам нужны оба вида карточки.
        if let demo = ProcessInfo.processInfo.environment["DOKA_DEMO_KEYBOARD"] { keyboardAdded = demo == "added" }
        #endif
        keyboardReady = keyboardAdded && KeyboardMailbox.shared?.isKeyboardReady == true
        DebugLog.write("микрофон разрешён: \(microphoneGranted), клавиатура добавлена: \(keyboardAdded), "
            + "полный доступ: \(keyboardReady)")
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
