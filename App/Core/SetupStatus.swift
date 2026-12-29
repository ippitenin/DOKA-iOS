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
    var isComplete: Bool { microphoneGranted && keyboardAdded && keyboardReady }

    func refresh() {
        microphone = AVAudioApplication.shared.recordPermission
        keyboardAdded = Self.isKeyboardAdded(Bundle.main.bundleIdentifier ?? "",
                                             enabled: UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? [])
        keyboardReady = keyboardAdded && KeyboardMailbox.shared?.isKeyboardReady == true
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
