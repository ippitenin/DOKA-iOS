import SwiftUI

extension RecordButton.Labels {
    /// Подписи в приложении. У клавиатуры свои строки, в её бандле.
    static let app = Self(start: L("dictation.start"), stop: L("dictation.stop"), cancel: L("common.cancel"),
                          transcribing: L("dictation.transcribing"))
}

/// Кнопка записи на главной.
struct RecordControl: View {
    @EnvironmentObject private var dictation: DictationController
    @ObservedObject private var voice = DictationController.shared.voice
    let onStart: () -> Void

    var body: some View {
        RecordButton(phase: phase,
                     labels: .app,
                     level: { Double(voice.value) },
                     onStart: onStart, onStop: { dictation.toggle() }, onCancel: { dictation.cancel() })
    }

    private var phase: RecordButton.Phase {
        switch dictation.state {
        case .recording: return .recording
        case .transcribing: return .transcribing
        case .idle, .error: return .idle
        }
    }
}

/// Запись над панелью вкладок, когда открыт другой раздел.
struct MiniRecorder: View {
    @EnvironmentObject private var dictation: DictationController
    @ObservedObject private var voice = DictationController.shared.voice

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            RecordingDrop(phase: dictation.state.isRecording ? .recording : .transcribing,
                          size: CGSize(width: 76, height: 28), halo: false) { Double(voice.value) }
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
