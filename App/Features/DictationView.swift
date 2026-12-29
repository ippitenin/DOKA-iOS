import SwiftUI

/// Экран диктовки: кнопка записи, живой уровень микрофона и результат.
struct DictationView: View {
    @EnvironmentObject private var dictation: DictationController
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var standby: StandbyController

    var body: some View {
        VStack(spacing: 28) {
            engineBanner
            statusText

            RecordButton(state: dictation.state, level: dictation.audioLevel) {
                dictation.toggle()
            }

            if case .transcribing = dictation.state {
                Button(role: .cancel) { dictation.cancel() } label: {
                    Text(L("common.cancel"))
                }
            } else if dictation.state.isRecording {
                Button(role: .destructive) { dictation.cancel() } label: {
                    Text(L("common.cancel"))
                }
            }

            if let text = dictation.lastText {
                ResultCard(text: text)
            }

            Spacer()

            Toggle(isOn: keepAliveBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("dictation.keepAlive"))
                    if settings.keepAlive { standbyStatus }
                    Text(L("dictation.keepAliveHelp"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .navigationTitle("DOKA")
    }

    private var keepAliveBinding: Binding<Bool> {
        Binding(
            get: { settings.keepAlive },
            set: { enabled in
                settings.keepAlive = enabled
                if enabled { standby.resume() } else { standby.stop() }
            }
        )
    }

    /// Переключатель — желание, эта строка — что происходит на самом деле.
    @ViewBuilder
    private var standbyStatus: some View {
        if let until = standby.activeUntil {
            Text(String(format: L("dictation.standbyUntil"), until.formatted(date: .omitted, time: .shortened)))
                .font(.caption)
                .foregroundStyle(.green)
        } else {
            Text(L("dictation.standbyFailed"))
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    /// Состояние движка показываем отдельно от состояния диктовки: пока
    /// система качает языковую модель, кнопка не должна выглядеть рабочей.
    @ViewBuilder
    private var engineBanner: some View {
        switch dictation.readiness {
        case .ready:
            EmptyView()
        case .preparing:
            HStack(spacing: 8) { ProgressView(); Text(L("common.preparing")) }
                .font(.footnote).foregroundStyle(.secondary)
        case .downloading(let progress):
            VStack(spacing: 6) {
                Text(L("common.downloading")).font(.footnote).foregroundStyle(.secondary)
                ProgressView(value: progress)
            }
        case .needsDownload:
            Button(L("common.download")) {
                Task { await dictation.prepareActiveEngine() }
            }
        case .needsAPIKey:
            VStack(spacing: 6) {
                Label(L("error.noAPIKey"), systemImage: "key").foregroundStyle(.orange)
                Text(L("dictation.openSettings"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        case .unsupported(let reason):
            Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
        case .failed(let message):
            Label(message, systemImage: "xmark.octagon")
                .foregroundStyle(.red).multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private var statusText: some View {
        switch dictation.state {
        case .idle:
            Text(L("dictation.tapToRecord")).foregroundStyle(.secondary)
        case .recording(let startedAt):
            TimelineView(.periodic(from: .now, by: 0.2)) { context in
                Text(clockMMSS(context.date.timeIntervalSince(startedAt)))
                    .font(.title2.monospacedDigit())
            }
        case .transcribing:
            HStack(spacing: 8) {
                ProgressView()
                Text(L("dictation.transcribing"))
            }
        case .error(let message):
            // Если о причине уже сказал баннер движка, второй раз не повторяем.
            if dictation.readiness.isReady {
                Text(message)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            } else {
                Text(L("dictation.tapToRecord")).foregroundStyle(.secondary)
            }
        }
    }
}

/// Круглая кнопка записи с кольцом, дышащим по уровню микрофона.
private struct RecordButton: View {
    let state: DictationController.State
    let level: Float
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(.tint.opacity(0.15))
                    .scaleEffect(1 + CGFloat(level) * 0.35)
                    .animation(.easeOut(duration: 0.08), value: level)
                Circle()
                    .fill(.tint)
                    .frame(width: 96, height: 96)
                Image(systemName: state.isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 160, height: 160)
        }
        .buttonStyle(.plain)
        .disabled({ if case .transcribing = state { return true } else { return false } }())
    }
}

private struct ResultCard: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Label(L("dictation.copied"), systemImage: "doc.on.clipboard")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                ShareLink(item: text)
            }
        }
        .padding()
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 14))
    }
}
