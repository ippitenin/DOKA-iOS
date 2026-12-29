import SwiftUI

/// Плеер одной записи: пуск, полоса с перемоткой, время. Ширина времени
/// постоянная, поэтому полоса при игре не дышит.
struct PlayerBar: View {
    let url: URL
    let recordID: UUID
    /// Длительность, пока файл не загружен.
    let fallbackDuration: TimeInterval
    @ObservedObject private var player = RecordingPlayer.shared
    @EnvironmentObject private var dictation: DictationController

    private var isCurrent: Bool { player.currentRecordID == recordID }
    private var duration: TimeInterval { isCurrent && player.duration > 0 ? player.duration : fallbackDuration }
    private var isPlaying: Bool { isCurrent && player.isPlaying }

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            Button { player.toggle(url: url, recordID: recordID) } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: DS.touch, height: DS.touch)
                    .background(DS.accent, in: Circle())
            }
            .buttonStyle(.plain)
            // Посреди диктовки плеер отобрал бы у неё микрофон.
            .disabled(dictation.state.isBusy)
            .accessibilityLabel(isPlaying ? L("player.pause") : L("player.play"))
            .accessibilityIdentifier("player.toggle")

            VStack(spacing: 0) {
                Slider(value: position, in: 0...max(duration, 0.01)) { editing in
                    player.isScrubbing = editing
                    if !editing { player.seek(to: player.currentTime) }
                }
                .tint(DS.accent)
                .accessibilityLabel(L("player.position"))
                HStack {
                    Text(clockMMSS(isCurrent ? player.currentTime : 0))
                    Spacer()
                    Text(clockMMSS(duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
        .padding(DS.Spacing.cardPadding)
    }

    private var position: Binding<Double> {
        Binding(get: { isCurrent ? player.currentTime : 0 }, set: { time in
            // Перемотка работает и до первого нажатия «Воспроизвести».
            guard player.ensureLoaded(url: url, recordID: recordID) else { return }
            player.currentTime = time
        })
    }
}
