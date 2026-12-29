import AudioToolbox

/// Звуковые метки диктовки, системные сигналы. На Mac это «Tink» и «Basso», на
/// iOS таких имён нет. Отдача под пальцем живёт отдельно, в `Haptics`.
///
/// Сигнала начала записи нет: он звучал бы уже в микрофон, и распознаванию
/// достался бы писк вместо первого слова. О начале говорит толчок.
@MainActor
enum SoundPlayer {
    enum Event {
        case recordStop, error
    }

    static func play(_ event: Event) {
        guard SettingsStore.shared.soundsEnabled else { return }
        switch event {
        case .recordStop: AudioServicesPlaySystemSound(1114)
        case .error: AudioServicesPlaySystemSound(1073)
        }
    }
}
