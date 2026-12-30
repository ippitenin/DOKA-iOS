#if DEBUG
import SwiftUI

/// Поле прямо над клавиатурой, как в «Заметках» и мессенджерах. Клавиатура
/// другой высоты сразу его сдвинет.
struct TypingProbe: View {
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        Color(uiColor: .systemBackground)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                TextField("…", text: $text)
                    .focused($isFocused)
                    .padding(DS.Spacing.m)
                    .accessibilityIdentifier("probe")
            }
            .onAppear { isFocused = true }
    }
}

/// Все состояния клавиатуры на одном экране, для снимков и проверки вёрстки:
///   dokactl keyboard
struct KeyboardGallery: View {
    private let labels = KeyboardPanel.Labels(
        record: .app, last: "last", undo: "undo", space: L("guide.keyboard.space"),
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
            .frame(height: KeyboardHeight.least)
    }
}
#endif
