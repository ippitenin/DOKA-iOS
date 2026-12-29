import SwiftUI

/// Кнопка записи, одна на приложение и клавиатуру. В покое коралловая капсула,
/// во время записи раскрывается в капельку с живой волной, по бокам отмена и
/// готово. Всё происходит на одном месте, соседи не двигаются.
struct RecordButton: View {
    enum Phase: Equatable { case idle, recording, transcribing }

    struct Labels {
        let start: String
        let stop: String
        let cancel: String
        let transcribing: String
    }

    let phase: Phase
    let labels: Labels
    var height: CGFloat = 68
    var isEnabled = true
    /// Вместо записи открыть приложение: клавиатура будит DOKA. Кнопка та же и
    /// на том же месте, но это `Link`, иначе iOS расширению открыть не даст.
    var wake: (title: String, url: URL)?
    let level: () -> Double
    let onStart: () -> Void
    let onStop: () -> Void
    let onCancel: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var side: CGFloat { height * 0.8 }

    var body: some View {
        ZStack {
            if phase == .idle {
                idleButton
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
            } else {
                HStack(spacing: DS.Spacing.l) {
                    sideButton("xmark", label: labels.cancel, action: onCancel)
                    drop
                    sideButton("checkmark", label: labels.stop, prominent: true, action: onStop)
                        // Место кнопки остаётся, чтобы капелька не съезжала.
                        .opacity(phase == .recording ? 1 : 0)
                        .disabled(phase != .recording)
                        .accessibilityHidden(phase != .recording)
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.82).combined(with: .opacity))
            }
        }
        // Кнопки и так крупные, дальше символы вылезают из кругов.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(height: height + DS.Spacing.l)
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : DS.Anim.record, value: phase == .idle)
        .animation(DS.Anim.control, value: phase)
    }

    @ViewBuilder
    private var idleButton: some View {
        if let wake {
            Link(destination: wake.url) { face(wake.title, symbol: "power") }
                .buttonStyle(RecordPressStyle())
                .simultaneousGesture(TapGesture().onEnded { Haptics.play(.start) })
                .accessibilityIdentifier("record.wake")
        } else {
            startButton
        }
    }

    private func face(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.title3.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, DS.Spacing.xxl)
            .frame(height: height - DS.Spacing.xs)
            .background(LinearGradient(colors: [DS.accent, DS.coral], startPoint: .top, endPoint: .bottom),
                        in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
            .shadow(color: DS.accent.opacity(0.45), radius: height * 0.24, y: height * 0.09)
            .contentShape(Capsule())
    }

    private var startButton: some View {
        Button(action: onStart) { face(labels.start, symbol: "mic.fill") }
        .buttonStyle(RecordPressStyle())
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityIdentifier("record.start")
        .onAppear { Haptics.prepare() }
    }

    /// Капелька тоже кнопка: остановить можно, не целясь в галочку.
    private var drop: some View {
        Button { if phase == .recording { onStop() } } label: {
            RecordingDrop(phase: phase == .recording ? .recording : .transcribing,
                          size: CGSize(width: height * 2.88, height: height), level: level)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(phase == .recording ? labels.stop : labels.transcribing)
        .accessibilityIdentifier("record.drop")
    }

    private func sideButton(_ symbol: String, label: String, prominent: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(prominent ? .white : .primary)
                .frame(width: side, height: side)
                .background(prominent ? DS.accent : .clear, in: Circle())
                .glassCapsule(interactive: true)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(prominent ? "record.stop" : "record.cancel")
    }
}

private struct RecordPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(DS.Anim.control, value: configuration.isPressed)
    }
}
