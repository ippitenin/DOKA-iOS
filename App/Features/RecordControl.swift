import SwiftUI

/// Кнопка записи. В покое коралловая капсула, во время записи раскрывается в
/// капельку с живой волной, по бокам отмена и готово.
struct RecordControl: View {
    @EnvironmentObject private var dictation: DictationController
    let onStart: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let drop = CGSize(width: 196, height: 68)
    private static let side: CGFloat = 54

    var body: some View {
        ZStack {
            if dictation.state.isBusy {
                HStack(spacing: DS.Spacing.l) {
                    sideButton("xmark", label: L("common.cancel")) { dictation.cancel() }
                    drop
                    sideButton("checkmark", label: L("dictation.stop"), prominent: true) { dictation.toggle() }
                        // Место кнопки остаётся, чтобы капелька не съезжала.
                        .opacity(dictation.state.isRecording ? 1 : 0)
                        .disabled(!dictation.state.isRecording)
                        .accessibilityHidden(!dictation.state.isRecording)
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.82).combined(with: .opacity))
            } else {
                startButton
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
            }
        }
        // Кнопки и так крупные, дальше символы вылезают из кругов.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(height: 84)
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : DS.Anim.record, value: dictation.state.isBusy)
        .animation(DS.Anim.control, value: dictation.state.isRecording)
    }

    private var startButton: some View {
        Button(action: onStart) {
            Label(L("dictation.start"), systemImage: "mic.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, DS.Spacing.xxl)
                .frame(height: 64)
                .background(LinearGradient(colors: [DS.accent, DS.coral], startPoint: .top, endPoint: .bottom),
                            in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
                .shadow(color: DS.accent.opacity(0.45), radius: 16, y: 6)
                .contentShape(Capsule())
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityHint(L("dictation.start.hint"))
        .accessibilityIdentifier("record.start")
        .onAppear { Haptics.prepare() }
    }

    /// Капелька тоже кнопка: остановить можно, не целясь в галочку.
    private var drop: some View {
        Button { if dictation.state.isRecording { dictation.toggle() } } label: {
            RecordingDrop(phase: dictation.state.isRecording ? .recording : .transcribing, size: Self.drop) {
                Double(dictation.audioLevel)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dictation.state.isRecording ? L("dictation.stop") : L("dictation.transcribing"))
        .accessibilityIdentifier("record.drop")
    }

    private func sideButton(_ symbol: String, label: String, prominent: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(prominent ? .white : .primary)
                .frame(width: Self.side, height: Self.side)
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

/// Запись над панелью вкладок, когда открыт другой раздел.
struct MiniRecorder: View {
    @EnvironmentObject private var dictation: DictationController

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            RecordingDrop(phase: dictation.state.isRecording ? .recording : .transcribing,
                          size: CGSize(width: 76, height: 28), halo: false) { Double(dictation.audioLevel) }
            if case .recording(let startedAt) = dictation.state {
                RecordingClock(startedAt: startedAt)
                    .font(.body.weight(.medium))
            } else {
                Text(L("dictation.transcribing"))
            }
            Spacer(minLength: 0)
            if dictation.state.isRecording {
                Button(L("dictation.stop")) { dictation.toggle() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(DS.accentText)
            } else {
                Button(L("common.cancel")) { dictation.cancel() }
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, DS.Spacing.l)
    }
}

/// Идущее время записи.
struct RecordingClock: View {
    let startedAt: Date

    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { context in
            Text(clockMMSS(context.date.timeIntervalSince(startedAt)))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
    }
}
