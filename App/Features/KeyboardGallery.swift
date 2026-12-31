#if DEBUG
import SwiftUI

/// Поле прямо над клавиатурой, как в «Заметках» и мессенджерах. Клавиатура
/// другой высоты сразу его сдвинет. Верхняя строка помнит, как далеко поле
/// уходило: скачок на несколько кадров иначе не поймать, тест смотрит реже.
struct TypingProbe: View {
    @State private var text = ""
    @State private var place: CGFloat = 0
    @State private var reach: ClosedRange<CGFloat>?
    @FocusState private var isFocused: Bool

    var body: some View {
        Color(uiColor: .systemBackground)
            .overlay(alignment: .top) {
                Button { reach = place...place } label: {
                    Text(verbatim: reach.map { "\($0.lowerBound) \($0.upperBound)" } ?? "—")
                }
                .accessibilityIdentifier("probe.reach")
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                TextField("…", text: $text)
                    .focused($isFocused)
                    .padding(DS.Spacing.m)
                    .accessibilityIdentifier("probe")
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { now in
                        place = now
                        if let old = reach { reach = min(old.lowerBound, now)...max(old.upperBound, now) }
                    }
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
