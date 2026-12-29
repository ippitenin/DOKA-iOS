import SwiftUI
import UIKit

/// Главный экран: DOKA готова, последняя диктовка и кнопка записи под пальцем.
struct HomeView: View {
    @EnvironmentObject private var dictation: DictationController
    @EnvironmentObject private var settings: SettingsStore
    @ObservedObject private var history = HistoryStore.shared
    @ObservedObject private var setup = SetupStatus.shared
    @Binding var showSetup: Bool

    @AppStorage("setupCardHidden") private var setupCardHidden = false
    @State private var microphoneDenied = false
    @State private var showCopied = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lastText: String? { dictation.lastText ?? history.lastText }

    var body: some View {
        // Обычно всё помещается и стоит по центру, при крупном шрифте или на
        // маленьком экране включается прокрутка.
        ViewThatFits(in: .vertical) {
            content.frame(maxHeight: .infinity)
            ScrollView { content.padding(.vertical, 12) }.scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .background { ambient.ignoresSafeArea() }
        .dsScreen()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: HomeRoute.settings) {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel(L("tab.settings"))
            }
        }
        .alert(L("microphone.denied.title"), isPresented: $microphoneDenied) {
            Button(L("common.openSettings")) { SystemSettings.open() }
            Button(L("common.cancel"), role: .cancel) {}
        } message: {
            Text(L("microphone.denied.message"))
        }
        .onChange(of: dictation.copies) { _, _ in confirmCopy() }
    }

    // MARK: - Середина

    private var content: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Group {
                switch dictation.state {
                case .recording(let startedAt): recordingHeader(startedAt)
                case .transcribing: transcribingHeader
                case .idle, .error: readyHeader
                }
            }
            .transition(.opacity)
            Spacer(minLength: 24)
            if !dictation.state.isBusy {
                cards.transition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DS.Spacing.screen)
        .animation(reduceMotion ? nil : DS.Anim.section, value: dictation.state.isBusy)
        .animation(reduceMotion ? nil : DS.Anim.section, value: dictation.state.isRecording)
    }

    private var readyHeader: some View {
        VStack(spacing: 0) {
            DokaBrandLogo(size: 116)
                .padding(.bottom, 22)
            Text(L("home.ready.title"))
                .font(.title.bold())
                .multilineTextAlignment(.center)
                .padding(.bottom, 6)
            Text(L("home.ready.subtitle"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func recordingHeader(_ startedAt: Date) -> some View {
        VStack(spacing: 8) {
            RecordingClock(startedAt: startedAt)
                .font(.system(size: 76, weight: .semibold, design: .rounded))
            Text(L("dictation.speak"))
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var transcribingHeader: some View {
        Text(L("dictation.transcribing"))
            .font(.title.bold())
    }

    private var cards: some View {
        VStack(spacing: DS.Spacing.stack) {
            EngineStatusCard()
            if !setup.isComplete, !setupCardHidden {
                SetupCard(onOpen: { showSetup = true }, onHide: { setupCardHidden = true })
            } else {
                StandbyCard()
            }
            if let lastText { LastDictationCard(text: lastText) }
        }
    }

    // MARK: - Низ и фон

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if case .error(let message) = dictation.state, dictation.readiness.isReady {
                notice(message, symbol: "exclamationmark.triangle.fill", tint: DS.Tone.warning)
            } else if showCopied {
                notice(L("dictation.copied"), symbol: "checkmark.circle.fill", tint: DS.Tone.ready)
            }
            RecordControl(onStart: start)
        }
        .padding(.bottom, 14)
        .animation(reduceMotion ? nil : DS.Anim.section, value: showCopied)
        .animation(reduceMotion ? nil : DS.Anim.section, value: dictation.state)
    }

    private func notice(_ text: String, symbol: String, tint: Color) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassCapsule()
        .padding(.horizontal, DS.Spacing.screen)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    @ViewBuilder
    private var ambient: some View {
        ZStack {
            // У заголовка слова гаснут: на телефоне он занимает всю ширину.
            FloatingWordsView()
                .mask {
                    LinearGradient(stops: [
                        .init(color: .black, location: 0.30), .init(color: .clear, location: 0.35),
                        .init(color: .clear, location: 0.46), .init(color: .black, location: 0.50)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .opacity(dictation.state.isBusy ? 0 : 1)
            if dictation.state.isRecording {
                ScreenGlow { Double(dictation.audioLevel) }
                    .transition(.opacity)
            }
        }
        .animation(DS.Anim.section, value: dictation.state)
    }

    // MARK: - Действия

    private func start() {
        Task {
            guard await setup.requestMicrophone() else {
                microphoneDenied = true
                return
            }
            dictation.toggle()
        }
    }

    private func confirmCopy() {
        showCopied = true
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            showCopied = false
        }
    }
}

/// Переход на страницу DOKA в системных Настройках.
enum SystemSettings {
    @MainActor static func open() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - Карточки

/// Последняя диктовка с быстрым копированием.
private struct LastDictationCard: View {
    let text: String

    private var title: some View {
        Text(L("home.lastDictation"))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .fixedSize()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // При крупном шрифте кнопка встаёт под подписью.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    title
                    Spacer(minLength: 0)
                    CopyButton(text: text)
                }
                VStack(alignment: .leading, spacing: 8) {
                    title
                    CopyButton(text: text)
                }
            }
            Text(text)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Spacing.cardPadding)
        .glassSurface(interactive: true)
        .contextMenu {
            ShareLink(item: text) { Label(L("common.share"), systemImage: "square.and.arrow.up") }
        }
    }
}

/// Дежурство для клавиатуры: включено ли и до какого времени.
struct StandbyCard: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var standby: StandbyController

    var body: some View {
        CardRow(title: L("standby.title"), icon: IconTile(symbol: "keyboard.fill", color: DS.Tile.keyboard),
                subtitle: status, help: L("standby.help")) {
            Toggle(L("standby.title"), isOn: enabled)
                .labelsHidden()
                .tint(DS.accent)
        }
        .padding(.vertical, 4)
        .glassSurface()
    }

    /// Переключатель показывает желание, подпись то, что происходит.
    private var status: String {
        guard settings.keepAlive else { return L("standby.off") }
        guard let until = standby.activeUntil else { return L("standby.failed") }
        return L("standby.until", until.formatted(date: .omitted, time: .shortened))
    }

    private var enabled: Binding<Bool> {
        Binding(get: { settings.keepAlive }, set: { isOn in
            settings.keepAlive = isOn
            if isOn { standby.resume() } else { standby.stop() }
        })
    }
}

/// Приглашение закончить настройку клавиатуры.
private struct SetupCard: View {
    let onOpen: () -> Void
    let onHide: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: "keyboard.fill", color: DS.Tile.keyboard, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("setup.card.title")).font(.headline)
                Text(L("setup.card.subtitle"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button(L("setup.card.open"), action: onOpen)
                .dsProminentButton()
                .controlSize(.small)
            Button(action: onHide) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle().inset(by: -12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("common.hide"))
        }
        .padding(DS.Spacing.cardPadding)
        .glassSurface()
    }
}

/// Движок ещё не готов: загрузка, нет ключа, не поддерживается.
private struct EngineStatusCard: View {
    @EnvironmentObject private var dictation: DictationController

    var body: some View {
        switch dictation.readiness {
        case .ready:
            EmptyView()
        case .preparing:
            row { ProgressView() } text: { Text(L("common.preparing")) }
        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 10) {
                Text(L("common.downloading")).font(.subheadline)
                ProgressView(value: progress).tint(DS.accent)
            }
            .padding(DS.Spacing.cardPadding)
            .glassSurface()
        case .needsDownload:
            row { symbol("arrow.down.circle", DS.accent) } text: { Text(L("error.modelNotDownloaded")) } action: {
                Button(L("common.download")) { Task { await dictation.prepareActiveEngine() } }
                    .dsProminentButton()
                    .controlSize(.small)
            }
        case .needsAPIKey:
            row { symbol("key.fill", DS.Tone.warning) } text: { Text(L("error.noAPIKey")) }
        case .unsupported(let reason):
            row { symbol("exclamationmark.triangle.fill", DS.Tone.warning) } text: { Text(reason) }
        case .failed(let reason):
            row { symbol("xmark.octagon.fill", DS.Tone.danger) } text: { Text(reason) }
        }
    }

    private func symbol(_ name: String, _ color: Color) -> some View {
        Image(systemName: name).foregroundStyle(color)
    }

    private func row(@ViewBuilder icon: () -> some View, @ViewBuilder text: () -> some View,
                     @ViewBuilder action: () -> some View = { EmptyView() }) -> some View {
        HStack(spacing: 12) {
            icon()
            text().font(.subheadline)
            Spacer(minLength: 0)
            action()
        }
        .padding(DS.Spacing.cardPadding)
        .glassSurface()
    }
}
