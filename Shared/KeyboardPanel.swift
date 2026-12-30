import SwiftUI

/// Панель клавиатуры DOKA: состояние, кнопка записи, знаки и правка. Только
/// вид, вся логика у `KeyboardViewController`. Лежит в общей папке, чтобы её
/// можно было снять и проверить внутри приложения.
///
/// Фон прозрачный: стекло под клавиатуру кладёт сама iOS, а свой цвет давал бы
/// полосу у верхнего края.
struct KeyboardPanel: View {
    struct Labels {
        let record: RecordButton.Labels
        let last: String
        let undo: String
        let space: String
        let newLine: String
        let delete: String
        let globe: String
    }

    enum Tone { case normal, ready, warning }

    let phase: RecordButton.Phase
    let message: String
    let tone: Tone
    let labels: Labels
    /// Есть что вставить кнопкой «Последняя».
    let hasLast: Bool
    /// Только что вставленное можно убрать.
    let canUndo: Bool
    let showsGlobe: Bool
    /// DOKA не дежурит: вместо «Диктовать» кнопка, которая её открывает.
    var wake: (title: String, url: URL)?
    let level: () -> Double
    let actions: Actions

    struct Actions {
        var start: () -> Void = {}
        var stop: () -> Void = {}
        var cancel: () -> Void = {}
        var type: (String) -> Void = { _ in }
        var delete: () -> Void = {}
        var insertLast: () -> Void = {}
        var undo: () -> Void = {}
        var globe: () -> Void = {}
    }

    private static let keyHeight: CGFloat = 44
    private static let gap: CGFloat = 6

    var body: some View {
        VStack(spacing: Self.gap) {
            status
            RecordButton(phase: phase, labels: labels.record, height: 60, wake: wake, level: level,
                         onStart: actions.start, onStop: actions.stop, onCancel: actions.cancel)
                // Высота у телефонов разная, вся разница достаётся этому месту.
                .frame(maxHeight: .infinity)
            HStack(spacing: Self.gap) {
                // Одна кнопка на двух работах: место и ширина у неё одни.
                KeyButton(label: canUndo ? labels.undo : labels.last, action: canUndo ? actions.undo : actions.insertLast) {
                    Image(systemName: canUndo ? "arrow.uturn.backward" : "text.insert")
                }
                .disabled(!canUndo && !hasLast)
                .frame(width: 58)
                ForEach([",", ".", "?", "!"], id: \.self) { mark in
                    KeyButton(label: mark, action: { actions.type(mark) }) { Text(mark).font(.title3) }
                }
                RepeatingKey(label: labels.delete, action: actions.delete).frame(width: 58)
            }
            .frame(height: Self.keyHeight)
            HStack(spacing: Self.gap) {
                if showsGlobe {
                    KeyButton(label: labels.globe, action: actions.globe) { Image(systemName: "globe") }.frame(width: 58)
                }
                KeyButton(label: labels.space, action: { actions.type(" ") }) { Text(labels.space).font(.callout) }
                KeyButton(label: labels.newLine, action: { actions.type("\n") }) { Image(systemName: "return") }
                    .frame(width: 88)
            }
            .frame(height: Self.keyHeight)
        }
        .padding(.horizontal, Self.gap)
        .padding(.top, DS.Spacing.s)
        .padding(.bottom, DS.Spacing.xs)
        .frame(maxHeight: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var status: some View {
        HStack(spacing: DS.Spacing.s) {
            DokaLogoMark(size: 16)
            Text(message)
                .font(.footnote)
                .foregroundStyle(tone == .warning ? AnyShapeStyle(DS.accentText) : AnyShapeStyle(.secondary))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .contentTransition(.opacity)
                .animation(DS.Anim.control, value: message)
                .accessibilityIdentifier("keyboard.message")
            Spacer(minLength: 0)
            Circle()
                .fill(DS.Tone.ready)
                .frame(width: 8, height: 8)
                .opacity(tone == .ready ? 1 : 0)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, DS.Spacing.s)
        // Место под две строки занято всегда: длинная подсказка ничего не сдвинет.
        .frame(height: 34)
    }
}

/// Клавиша в тон системным. Нажатие темнит её саму и даёт лёгкий толчок.
private struct KeyButton<Content: View>: View {
    let label: String
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button {
            Haptics.play(.key)
            action()
        } label: {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(KeyStyle())
        .accessibilityLabel(label)
    }
}

private struct KeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        KeyFace(isPressed: configuration.isPressed) { configuration.label }
    }
}

private struct KeyFace<Content: View>: View {
    let isPressed: Bool
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.key, style: .continuous)
        content
            .foregroundStyle(.primary.opacity(isEnabled ? 1 : 0.3))
            .background(shape.fill(Color.white.opacity(scheme == .dark ? (isPressed ? 0.30 : 0.16) : (isPressed ? 0.45 : 0.92)))
                .shadow(color: .black.opacity(scheme == .dark ? 0.25 : 0.16), radius: 0.5, y: 1))
            .contentShape(shape)
    }
}

/// Стирание: одно касание, один знак. При удержании повторяется и разгоняется,
/// как у системной клавиатуры.
private struct RepeatingKey: View {
    let label: String
    let action: () -> Void
    @State private var repeating: Task<Void, Never>?
    /// ЛОВУШКА: оборванный системой жест `onEnded` не присылает, и стирание шло
    /// бы дальше само. Это состояние SwiftUI сбрасывает и при обрыве.
    @GestureState private var isTouched = false

    var body: some View {
        KeyFace(isPressed: repeating != nil) {
            Image(systemName: "delete.left").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .gesture(DragGesture(minimumDistance: 0)
            .updating($isTouched) { _, isTouched, _ in isTouched = true }
            .onChanged { _ in start() }
            .onEnded { _ in stop() })
        .onChange(of: isTouched) { _, isTouched in if !isTouched { stop() } }
        .onDisappear(perform: stop)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits([.isButton, .isKeyboardKey])
        .accessibilityAction { action() }
    }

    private func start() {
        guard repeating == nil else { return }
        fire()
        repeating = Task {
            try? await Task.sleep(for: .milliseconds(420))
            var pause = 95
            while !Task.isCancelled {
                fire()
                try? await Task.sleep(for: .milliseconds(pause))
                pause = max(38, pause - 3)
            }
        }
    }

    private func fire() {
        Haptics.play(.key)
        action()
    }

    private func stop() {
        repeating?.cancel()
        repeating = nil
    }
}
