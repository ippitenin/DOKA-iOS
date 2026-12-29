import SwiftUI

/// Настройки: движок, язык, ключ сетевого сервиса.
struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var keyDraft = ""
    @State private var keySaved = false
    @State private var readiness: EngineReadiness = .ready

    var body: some View {
        Form {
            Section(L("settings.engine")) {
                Picker(L("settings.engine"), selection: $settings.engineID) {
                    ForEach(SpeechEngineID.allCases) { id in
                        Text(id.title).tag(id)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()

                readinessRow

                if settings.engineID == .tinyASR {
                    Text(L("engine.tinyasr.note"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section(L("settings.language")) {
                Picker(L("settings.language"), selection: $settings.language) {
                    ForEach(TranscriptionLanguage.all) { language in
                        Text(language.title).tag(language.id)
                    }
                }
                .labelsHidden()
            }

            if settings.engineID == .nexara {
                Section(L("settings.apiKey")) {
                    SecureField(L("settings.apiKey"), text: $keyDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(L("settings.apiKeySave")) { saveKey() }
                        .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                    if keySaved {
                        Label(L("settings.apiKeySaved"), systemImage: "checkmark.seal")
                            .foregroundStyle(.green)
                    }
                }
            }

            Section {
                NavigationLink(L("tab.dictionary")) { DictionaryView() }
            }

            Section {
                // На движок со своим детектором речи переключатель не влияет.
                if SpeechEngineFactory.engine(for: settings.engineID).wantsSilenceRemoval {
                    Toggle(L("settings.silenceRemoval"), isOn: $settings.silenceRemoval)
                }
                Toggle(L("settings.sounds"), isOn: $settings.soundsEnabled)
                Toggle(L("settings.saveHistory"), isOn: $settings.saveHistory)
            }

            Section {
                LabeledContent(L("settings.version"), value: Self.version)
            } footer: {
                Text(L("settings.keyboardHint"))
            }
        }
        .navigationTitle(L("tab.settings"))
        .task { refreshReadiness() }
        .onChange(of: settings.engineID) { _, _ in refreshReadiness() }
    }

    @ViewBuilder
    private var readinessRow: some View {
        switch readiness {
        case .ready:
            Label(L("common.ready"), systemImage: "checkmark.circle")
                .foregroundStyle(.green)
        case .needsAPIKey:
            Label(L("error.noAPIKey"), systemImage: "key")
                .foregroundStyle(.orange)
        case .needsDownload:
            Button(L("common.download")) { prepareEngine() }
        case .downloading(let progress):
            ProgressView(value: progress)
        case .preparing:
            HStack { ProgressView(); Text(L("common.preparing")) }
        case .unsupported(let reason):
            Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
        case .failed(let message):
            Label(message, systemImage: "xmark.octagon").foregroundStyle(.red)
        }
    }

    /// Готовность спрашиваем по событию, а не из тела вью: у сетевого движка
    /// внутри чтение Keychain, и на каждый кадр это дорого.
    private func refreshReadiness() {
        readiness = SpeechEngineFactory.engine(for: settings.engineID).readiness
        if case .needsDownload = readiness { prepareEngine() }
    }

    private func prepareEngine() {
        let engine = SpeechEngineFactory.engine(for: settings.engineID)
        Task {
            try? await engine.prepare()
            readiness = engine.readiness
        }
    }

    private static var version: String {
        let bundle = Bundle.main
        let short = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = bundle.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    private func saveKey() {
        let key = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        keySaved = KeychainHelper.setAPIKey(key, account: settings.keychainAccount)
        if keySaved {
            keyDraft = ""
            refreshReadiness()
        }
    }
}
