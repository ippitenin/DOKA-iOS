import SwiftUI

/// Выбор движка распознавания и всё, что ему нужно для работы: ключ, загрузка.
struct EngineView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var active: ActiveEngine
    @State private var keyDraft = ""
    @State private var keySaved = false

    var body: some View {
        CardScroll {
            Card {
                ForEach(Array(SpeechEngineID.allCases.enumerated()), id: \.element) { index, engine in
                    if index > 0 { CardDivider() }
                    ChoiceRow(title: engine.title, subtitle: engine.about, isSelected: settings.engineID == engine) {
                        settings.engineID = engine
                    }
                }
            }
            // Состояние выбранного движка всегда на одном месте.
            Card(header: L("engine.status")) { status.frame(minHeight: 52) }
            if settings.engineID == .nexara { keyCard }
            if SpeechEngineFactory.engine(for: settings.engineID).wantsSilenceRemoval {
                Card {
                    CardToggle(title: L("settings.silenceRemoval"), help: L("settings.silenceRemoval.help"),
                               isOn: $settings.silenceRemoval)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(L("settings.engine"))
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var status: some View {
        switch active.readiness {
        case .ready:
            row("checkmark.circle.fill", DS.Tone.ready, L("common.ready"))
        case .preparing:
            row("hourglass", DS.accentText, L("common.preparing"))
        case .downloading(let progress):
            HStack(spacing: DS.Spacing.m) {
                ProgressView(value: progress).tint(DS.accent)
                Text(progress.formatted(.percent.precision(.fractionLength(0))))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    // Место под «100 %», чтобы полоса не дёргалась.
                    .frame(minWidth: 52, alignment: .trailing)
            }
            .padding(.horizontal, DS.Spacing.cardPadding)
        case .needsDownload:
            download(L("error.modelNotDownloaded"))
        case .needsAPIKey:
            row("key.fill", DS.Tone.warning, L("engine.needsKey"))
        case .unsupported(let reason):
            row("exclamationmark.triangle.fill", DS.Tone.warning, reason)
        case .failed(let reason) where settings.engineID == .whisperKit && !WhisperModelStore.modelExists:
            download(reason)
        case .failed(let reason):
            row("xmark.octagon.fill", DS.Tone.danger, reason)
        }
    }

    private func download(_ reason: String) -> some View {
        HStack(spacing: DS.Spacing.m) {
            Text(reason).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(L("common.download")) { Task { await active.prepare(download: true) } }
                .dsProminentButton()
                .controlSize(.small)
        }
        .padding(.horizontal, DS.Spacing.cardPadding)
        .padding(.vertical, DS.Spacing.s)
    }

    private func row(_ symbol: String, _ color: Color, _ text: String) -> some View {
        HStack(spacing: DS.Spacing.m) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DS.Spacing.cardPadding)
        .padding(.vertical, DS.Spacing.s)
    }

    private var keyCard: some View {
        Card(header: L("settings.apiKey"), footer: L("settings.apiKey.help")) {
            HStack(spacing: DS.Spacing.m) {
                SecureField(L("settings.apiKey.placeholder"), text: $keyDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(saveKey)
                    .onChange(of: keyDraft) { _, draft in if !draft.isEmpty { keySaved = false } }
                Button(action: saveKey) {
                    // Обе подписи лежат друг на друге, кнопка держит ширину.
                    ZStack {
                        Text(L("common.save")).opacity(keySaved ? 0 : 1)
                        Image(systemName: "checkmark").opacity(keySaved ? 1 : 0)
                    }
                }
                .dsProminentButton()
                .controlSize(.small)
                .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty && !keySaved)
                .accessibilityLabel(keySaved ? L("settings.apiKeySaved") : L("common.save"))
            }
            .padding(.horizontal, DS.Spacing.cardPadding)
            .frame(minHeight: 52)
        }
    }

    private func saveKey() {
        let key = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        keySaved = KeychainHelper.setAPIKey(key, account: settings.keychainAccount)
        Haptics.play(keySaved ? .success : .error)
        guard keySaved else { return }
        keyDraft = ""
        Task { await active.prepare() }
    }
}
