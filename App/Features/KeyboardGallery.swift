#if DEBUG
import SwiftUI

/// Все состояния клавиатуры на одном экране, для снимков и проверки вёрстки:
///   dokactl keyboard
struct KeyboardGallery: View {
    private let labels = KeyboardPanel.Labels(
        record: .init(start: L("dictation.start"), stop: L("dictation.stop"), cancel: L("common.cancel"),
                      transcribing: L("dictation.transcribing")),
        last: "last", undo: "undo", space: L("dictation.start").count > 7 ? "пробел" : "space",
        newLine: "return", delete: "delete", globe: "globe")

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.s) {
                panel(.idle, L("standby.until", "12:40"), .ready, last: true)
                panel(.recording, L("dictation.speak"), .normal, last: true)
                panel(.transcribing, L("dictation.transcribing"), .normal, last: true)
                panel(.idle, L("home.lastDictation.empty"), .warning, undo: true, globe: true, wakes: true)
            }
        }
        .background(Color(uiColor: .systemGray5))
    }

    private func panel(_ phase: RecordButton.Phase, _ message: String, _ tone: KeyboardPanel.Tone,
                       last: Bool = false, undo: Bool = false, globe: Bool = false,
                       wakes: Bool = false) -> some View {
        KeyboardPanel(phase: phase, message: message, tone: tone, labels: labels, hasLast: last, canUndo: undo,
                      showsGlobe: globe, wake: wakes ? (L("standby.turnOnDoka"), KeyboardChannel.wakeURL) : nil,
                      level: { 0.7 }, actions: .init())
    }
}
#endif
