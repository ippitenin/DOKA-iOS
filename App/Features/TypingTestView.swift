import SwiftUI

/// Тест скорости печати: набрать фразу на системной клавиатуре. Скорость нужна
/// дашборду, чтобы сравнить голос с пальцами. По образцу DOKA-macOS.
struct TypingTestView: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTyping: Bool

    private let phrases = TypingPhrases.forCurrentLocale()
    @State private var index = 0
    @State private var typed = ""
    @State private var startedAt: Date?
    @State private var result: Double?

    private var phrase: String { phrases[index] }

    var body: some View {
        NavigationStack {
            CardScroll {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    Text(coloredPhrase)
                        .font(.title3.weight(.medium))
                        .lineSpacing(DS.Spacing.xs)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        // Фразы разной длины, а место под них одно.
                        .background(alignment: .topLeading) { reservedPhrases }
                    ProgressView(value: Double(min(typed.count, phrase.count)), total: Double(phrase.count))
                        .tint(DS.accent)
                    Text(status)
                        .font(.subheadline.weight(result == nil ? .regular : .semibold))
                        .foregroundStyle(result == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(DS.accentText))
                        .accessibilityIdentifier("test.status")
                }
                .padding(DS.Spacing.cardPadding)
                .glassSurface()
                .contentShape(Rectangle())
                .onTapGesture { isTyping = true }
                .overlay { hiddenField }

                Button { next() } label: {
                    Label(L("dashboard.test.shuffle"), systemImage: "shuffle").frame(maxWidth: .infinity)
                }
                .dsSecondaryButton()
            }
            .navigationTitle(L("dashboard.test.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(L("common.done")) { dismiss() }.fontWeight(.semibold) }
            }
        }
        .task {
            index = Int.random(in: phrases.indices)
            isTyping = true
        }
        .onChange(of: typed) { measure() }
    }

    private var reservedPhrases: some View {
        ZStack(alignment: .topLeading) {
            ForEach(phrases, id: \.self) { phrase in
                Text(phrase).font(.title3.weight(.medium)).lineSpacing(DS.Spacing.xs)
            }
        }
        .hidden()
        .accessibilityHidden(true)
    }

    /// Поле, которое ловит клавиатуру. Исправления выключены, иначе система
    /// печатала бы за человека.
    private var hiddenField: some View {
        TextField(L("dashboard.test.title"), text: $typed)
            .autocorrectionDisabled()
            .keyboardType(.default)
            .focused($isTyping)
            .frame(width: 1, height: 1)
            .opacity(0.02)
            .allowsHitTesting(false)
            .disabled(result != nil)
    }

    private var status: String {
        if let result { return L("dashboard.test.result", Int(result.rounded())) }
        if settings.typingSpeedWPM > 0, typed.isEmpty {
            return L("dashboard.test.lastResult", Int(settings.typingSpeedWPM.rounded()))
        }
        return L("dashboard.test.prompt")
    }

    /// Верное тёмным, ошибки красным, место курсора подсвечено.
    private var coloredPhrase: AttributedString {
        let expected = Array(phrase)
        let actual = Array(typed)
        var text = AttributedString()
        for (position, character) in expected.enumerated() {
            var piece = AttributedString(String(character))
            if position < actual.count {
                let isRight = actual[position] == character
                piece.foregroundColor = isRight ? .primary : DS.Tone.danger
                if !isRight { piece.backgroundColor = DS.Tone.danger.opacity(0.18) }
            } else if position == actual.count, result == nil {
                piece.foregroundColor = .primary
                piece.backgroundColor = DS.accent.opacity(0.35)
            } else {
                piece.foregroundColor = .secondary
            }
            text.append(piece)
        }
        return text
    }

    private func measure() {
        if startedAt == nil, !typed.isEmpty { startedAt = Date() }
        guard result == nil, let startedAt, typed.count >= phrase.count else { return }
        let elapsed = Date().timeIntervalSince(startedAt)
        guard elapsed > 0.2 else { return }
        let speed = Double(phrase.dokaWordCount) / (elapsed / 60)
        result = speed
        settings.typingSpeedWPM = speed
        isTyping = false
        Haptics.play(.success)
    }

    private func next() {
        var other = index
        while other == index, phrases.count > 1 { other = Int.random(in: phrases.indices) }
        index = other
        typed = ""
        startedAt = nil
        result = nil
        isTyping = true
    }
}
