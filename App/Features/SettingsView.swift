import SwiftUI

/// Настройки карточками. Списки выбора и длинные темы живут на своих страницах,
/// на первой только то, что переключают одним нажатием.
struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @ObservedObject private var setup = SetupStatus.shared
    @ObservedObject private var history = HistoryStore.shared
    @State private var showSetup = false
    @State private var confirmation: Confirmation?

    private enum Confirmation: Identifiable {
        case audio, history
        var id: Self { self }
    }

    var body: some View {
        CardScroll {
            Card {
                link(.guide, L("guide.title"), symbol: "questionmark", color: DS.accent)
            }
            recognition
            keyboard
            actionButton
            feedback
            data
            app
        }
        .navigationTitle(L("tab.settings"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: SettingsRoute.self) { route in
            switch route {
            case .engine: EngineView()
            case .language: LanguageView()
            case .about: AboutView()
            case .guide: GuideView()
            case .actionButton: GuideTopicView(topic: .actionButton)
            }
        }
        .sheet(isPresented: $showSetup) { SetupView() }
        .confirmationDialog(confirmation == .history ? L("settings.clearHistory.message") : L("settings.clearAudio.message"),
                            isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
                            titleVisibility: .visible, presenting: confirmation) { kind in
            Button(kind == .history ? L("settings.clearHistory") : L("settings.clearAudio"), role: .destructive) {
                Haptics.play(.warning)
                RecordingPlayer.shared.stop()
                if kind == .history { history.clear() } else { AudioStore.shared.removeAll() }
            }
        }
        .onChange(of: settings.audioRetention) { _, retention in
            if let days = retention.days { history.pruneAudio(olderThan: days) }
        }
    }

    private var recognition: some View {
        Card(header: L("settings.recognition")) {
            link(.engine, L("settings.engine"), symbol: "waveform", color: DS.Tile.files, value: settings.engineID.title)
            CardDivider(leading: Self.textEdge)
            link(.language, L("settings.language"), symbol: "globe", color: DS.Tile.dashboard,
                 // Полное «Автоопределение» на узком экране ломало бы строку.
                 value: settings.language == "auto" ? L("lang.auto.short")
                     : TranscriptionLanguage.all.first { $0.id == settings.language }?.title ?? "")
        }
    }

    private var keyboard: some View {
        Card(header: L("settings.keyboard")) {
            if setup.keyboardAdded {
                StandbyRow()
                CardDivider(leading: Self.textEdge)
                CardToggle(title: L("settings.smartSpacing"), icon: IconTile(symbol: "space", color: DS.Tile.general),
                           help: L("settings.smartSpacing.help"), isOn: $settings.smartSpacing)
                CardDivider(leading: Self.textEdge)
            }
            Button { showSetup = true } label: {
                CardLink(title: L("settings.setup"), icon: IconTile(symbol: "checklist", color: DS.Tile.service),
                         value: setup.isComplete ? L("settings.setup.done") : L("settings.setup.needed"))
            }
            .dsPressable()
            .accessibilityIdentifier("settings.setup")
        }
    }

    private var actionButton: some View {
        Card(header: L("guide.action.title")) {
            link(.actionButton, L("settings.action.setUp"), symbol: "button.horizontal.top.press.fill", color: DS.Tile.dictionary)
            CardDivider(leading: Self.textEdge)
            CardToggle(title: L("guide.pause.title"), icon: IconTile(symbol: "stopwatch.fill", color: DS.Tile.sound),
                       help: L("guide.pause.note"), isOn: $settings.stopsOnPause)
        }
    }

    private var feedback: some View {
        Card(header: L("settings.feedback")) {
            CardToggle(title: L("settings.sounds"), icon: IconTile(symbol: "speaker.wave.2.fill", color: DS.Tile.sound),
                       help: L("settings.sounds.help"), isOn: $settings.soundsEnabled)
            CardDivider(leading: Self.textEdge)
            CardToggle(title: L("settings.haptics"), icon: IconTile(symbol: "iphone.radiowaves.left.and.right", color: DS.Tile.library),
                       help: L("settings.haptics.help"), isOn: $settings.hapticsEnabled)
        }
    }

    private var data: some View {
        Card(header: L("settings.data")) {
            CardToggle(title: L("settings.saveHistory"), icon: IconTile(symbol: "clock.fill", color: DS.Tile.history),
                       isOn: $settings.saveHistory)
            CardDivider(leading: Self.textEdge)
            CardToggle(title: L("settings.saveAudio"), icon: IconTile(symbol: "mic.fill", color: DS.Tile.dictionary),
                       help: L("settings.saveAudio.help"), isOn: $settings.saveAudio)
                .disabled(!settings.saveHistory)
            CardDivider(leading: Self.textEdge)
            // Строка видна всегда и лишь гаснет: появляясь, она сдвигала бы остальные.
            Menu {
                Picker(L("settings.audioRetention"), selection: $settings.audioRetention) {
                    ForEach(AudioRetention.allCases) { Text($0.title).tag($0) }
                }
            } label: {
                CardLink(title: L("settings.audioRetention"), icon: IconTile(symbol: "calendar", color: DS.Tile.general),
                         value: settings.audioRetention.title)
            }
            .buttonStyle(.plain)
            .disabled(!settings.saveAudio || !settings.saveHistory)
            CardDivider()
            destructive(L("settings.clearAudio"), .audio)
            CardDivider()
            destructive(L("settings.clearHistory"), .history).disabled(history.records.isEmpty)
        }
    }

    private var app: some View {
        Card(header: L("settings.app")) {
            Button { SystemSettings.open() } label: {
                CardLink(title: L("settings.appLanguage"), icon: IconTile(symbol: "character.bubble.fill", color: DS.Tile.dashboard),
                         value: Self.appLanguage)
            }
            .dsPressable()
            CardDivider(leading: Self.textEdge)
            link(.about, L("about.title"), symbol: "info", color: DS.accent, value: AppVersion.short)
        }
    }

    // MARK: - Строки

    private static let textEdge = Card<EmptyView>.textEdge

    private static var appLanguage: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return (Locale(identifier: code).localizedString(forLanguageCode: code) ?? code).capitalized
    }

    private func link(_ route: SettingsRoute, _ title: String, symbol: String, color: Color, value: String? = nil) -> some View {
        NavigationLink(value: route) {
            CardLink(title: title, icon: IconTile(symbol: symbol, color: color), value: value)
        }
        .dsPressable()
        .accessibilityIdentifier("settings.\(route)")
    }

    private func destructive(_ title: String, _ kind: Confirmation) -> some View {
        Button { confirmation = kind } label: {
            Text(title)
                .foregroundStyle(DS.Tone.dangerText)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .padding(.horizontal, DS.Spacing.cardPadding)
        }
        .dsPressable()
    }
}

enum SettingsRoute: Hashable {
    case engine, language, about, guide, actionButton
}

enum AppVersion {
    static let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    static let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
}

/// Строка выбора одного из нескольких. Место под галочку есть у каждой.
struct ChoiceRow: View {
    let title: String
    var subtitle: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            guard !isSelected else { return }
            Haptics.play(.selection)
            action()
        } label: {
            CardRow(title: title, subtitle: subtitle) {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(DS.accentText)
                    .opacity(isSelected ? 1 : 0)
            }
        }
        .dsPressable()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct LanguageView: View {
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        CardScroll {
            Card(footer: settings.engineID == .tinyASR ? L("settings.language.tinyasr") : nil) {
                ForEach(Array(TranscriptionLanguage.all.enumerated()), id: \.element.id) { index, language in
                    if index > 0 { CardDivider() }
                    ChoiceRow(title: language.title, isSelected: settings.language == language.id) {
                        settings.language = language.id
                    }
                }
            }
        }
        .navigationTitle(L("settings.language"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
