import AudioToolbox
import Foundation
import UIKit

/// Звуковые метки состояний диктовки. На macOS это были системные NSSound
/// («Pop», «Tink», «Funk», «Basso») — на iOS таких имён нет, поэтому берём
/// системные идентификаторы и подкрепляем тактильной отдачей: телефон часто
/// лежит беззвучным, и вибрация оказывается единственным откликом.
@MainActor
enum SoundPlayer {
    enum Event {
        case recordStart, recordStop, cancel, error
    }

    static func play(_ event: Event) {
        guard SettingsStore.shared.soundsEnabled else { return }
        switch event {
        case .recordStart:
            AudioServicesPlaySystemSound(1113)          // «begin record»
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .recordStop:
            AudioServicesPlaySystemSound(1114)          // «end record»
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .cancel:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error:
            AudioServicesPlaySystemSound(1073)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}
