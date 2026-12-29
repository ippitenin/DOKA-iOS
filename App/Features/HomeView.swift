import SwiftUI
import UIKit

/// Главный экран: DOKA готова, последняя диктовка и кнопка записи под пальцем.
///
/// У каждого блока своё постоянное место. Во время записи шапка меняется на
/// время, а карточки гаснут, но размеры остаются, и ничего не сдвигается.
struct HomeView: View {
    @EnvironmentObject private var dictation: DictationController
    @EnvironmentObject private var engine: ActiveEngine
    @ObservedObject private var history = HistoryStore.shared
    @ObservedObject private var setup = SetupStatus.shared
    @Binding var showSetup: Bool
    let openSettings: () -> Void

    @State private var microphoneDenied = false
    @State private var showCopied = false
    @State private var height: CGFloat = 0
    @State private var logoBottom: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lastText: String? { dictation.lastText ?? history.lastText }
    private var isBusy: Bool { dictation.state.isBusy }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: DS.Spacing.s)
                header
                Spacer(minLength: DS.Spacing.xl)
                cards
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DS.Spacing.screen)
            // Высота экрана, а при крупном шрифте сколько нужно, с прокруткой.
            .frame(maxWidth: .infinity, minHeight: height)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .safeAreaBar(edge: .bottom, spacing: 0) { bottomBar }
        .background { ambient.ignoresSafeArea() }
        .dsScreen()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: HomeRoute.settings) { Image(systemName: "gearshape") }
                    .accessibilityLabel(L("tab.settings"))
                    .accessibilityIdentifier("home.settings")
            }
        }
        .alert(L("microphone.denied.title"), isPresented: $microphoneDenied) {
            Button(L("common.openSettings")) { SystemSettings.open() }
            Button(L("common.cancel"), role: .cancel) {}
        } message: {
            Text(L("microphone.denied.message"))
        }
        .task(id: dictation.copies) {
            guard dictation.copies > 0 else { return }
            showCopied = true
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            showCopied = false
        }
    }

    // MARK: - Шапка

    /// Место всегда по размеру готового вида, остальные стоят в его центре.
    private var header: some View {
        readyHeader
            .opacity(isBusy ? 0 : 1)
            .accessibilityHidden(isBusy)
            .overlay {
                ZStack {
                    if case .recording(let startedAt) = dictation.state {
                        recordingHeader(startedAt).transition(.opacity)
                    } else if dictation.state == .transcribing {
                        Text(L("dictation.transcribing"))
                            .font(.title.bold())
                            .transition(.opacity)
                    }
                }
            }
            .animation(reduceMotion ? nil : DS.Anim.section, value: dictation.state)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home.header")
    }

    private var readyHeader: some View {
        VStack(spacing: 0) {
            // На низком экране логотип меньше, чтобы всё поместилось без прокрутки.
            DokaBrandLogo(size: height > 0 && height < 480 ? 72 : 112)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { logoBottom = $0 }
                .padding(.bottom, DS.Spacing.xl)
            Text(L("home.ready.title"))
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .padding(.bottom, DS.Spacing.xs)
            Text(L("home.ready.subtitle"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func recordingHeader(_ startedAt: Date) -> some View {
        VStack(spacing: DS.Spacing.s) {
            RecordingClock(startedAt: startedAt)
                .font(.system(size: 72, weight: .semibold, design: .rounded))
            Text(L("dictation.speak"))
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Карточки

    private var cards: some View {
        VStack(spacing: DS.Spacing.stack) {
            if setup.keyboardAdded { StandbyCard() } else { KeyboardInvitation(isLost: setup.keyboard == .lost) { showSetup = true } }
            LastDictationCard(text: lastText)
        }
        .opacity(isBusy ? 0 : 1)
        .allowsHitTesting(!isBusy)
        .accessibilityHidden(isBusy)
        .animation(reduceMotion ? nil : DS.Anim.section, value: isBusy)
    }

    // MARK: - Низ и фон

    private var bottomBar: some View {
        VStack(spacing: DS.Spacing.s) {
            // Постоянная полоса под сообщения: они появляются, ничего не двигая.
            ZStack { notice }
                .frame(height: DS.touch)
                .animation(reduceMotion ? nil : DS.Anim.section, value: showCopied)
                .animation(reduceMotion ? nil : DS.Anim.section, value: dictation.wake)
                .animation(reduceMotion ? nil : DS.Anim.section, value: dictation.state)
            RecordControl(onStart: start)
        }
        .padding(.horizontal, DS.Spacing.screen)
        .padding(.bottom, DS.Spacing.m)
    }

    @ViewBuilder
    private var notice: some View {
        if case .error(let message) = dictation.state, engine.readiness.isReady {
            NoticePill(text: message, symbol: "exclamationmark.triangle.fill", tint: DS.Tone.warning)
        } else if isBusy {
            EmptyView()
        } else if dictation.wake == .ready {
            NoticePill(text: L("home.returnHint"), symbol: "arrow.uturn.backward.circle.fill", tint: DS.Tone.ready)
        } else if showCopied {
            NoticePill(text: L("dictation.copied"), symbol: "checkmark.circle.fill", tint: DS.Tone.ready)
        } else {
            EngineNotice(openSettings: openSettings)
        }
    }

    private var ambient: some View {
        ZStack(alignment: .top) {
            // Слова плывут только по бокам логотипа: ниже их перекрывали бы
            // заголовок и карточки, и торчали бы обрывки.
            FloatingWordsView()
                .frame(height: logoBottom)
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0.28), .init(color: .black, location: 0.48),
                        .init(color: .black, location: 0.82), .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .opacity(isBusy ? 0 : 1)
            if dictation.state.isRecording {
                ScreenGlow { Double(dictation.audioLevel) }
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(DS.Anim.section, value: dictation.state)
    }

    // MARK: - Действия

    private func start() {
        guard setup.microphoneGranted else {
            Task {
                if await setup.requestMicrophone() { dictation.toggle() } else { microphoneDenied = true }
            }
            return
        }
        dictation.toggle()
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

/// Последняя диктовка. Место под две строки занято всегда, поэтому новая
/// диктовка соседей не сдвигает.
private struct LastDictationCard: View {
    let text: String?

    private var title: some View {
        Text(L("home.lastDictation"))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .fixedSize()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            // При крупном шрифте кнопка встаёт под подписью.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.m) {
                    title
                    Spacer(minLength: 0)
                    copyButton
                }
                VStack(alignment: .leading, spacing: DS.Spacing.s) {
                    title
                    copyButton
                }
            }
            Text(text ?? L("home.lastDictation.empty"))
                .foregroundStyle(text == nil ? .secondary : .primary)
                .lineLimit(2, reservesSpace: true)
                .accessibilityIdentifier("excerpt")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Spacing.cardPadding)
        .glassSurface()
        .contextMenu {
            if let text { ShareLink(item: text) { Label(L("common.share"), systemImage: "square.and.arrow.up") } }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.last")
    }

    private var copyButton: some View {
        CopyButton(text: text ?? "")
            .opacity(text == nil ? 0 : 1)
            .disabled(text == nil)
            .accessibilityHidden(text == nil)
    }
}

/// Дежурство для клавиатуры: включено ли и до какого времени.
struct StandbyCard: View {
    var body: some View {
        StandbyRow()
            .glassSurface()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home.keyboard")
    }
}

/// Та же строка нужна на странице клавиатуры в настройках.
struct StandbyRow: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var standby: StandbyController

    var body: some View {
        CardRow(title: L("standby.title"), icon: IconTile(symbol: "keyboard.fill", color: DS.Tile.keyboard),
                subtitle: status, help: L("standby.help")) {
            Toggle(L("standby.title"), isOn: enabled)
                .labelsHidden()
                .tint(DS.accent)
        }
    }

    /// Переключатель показывает желание, подпись то, что происходит.
    private var status: String {
        guard settings.keepAlive else { return L("standby.off") }
        if let until = standby.activeUntil {
            return L("standby.until", until.formatted(date: .omitted, time: .shortened))
        }
        return standby.hasFailed ? L("standby.failed") : L("standby.on")
    }

    private var enabled: Binding<Bool> {
        Binding(get: { settings.keepAlive }, set: { isOn in
            settings.keepAlive = isOn
            if isOn { standby.resume() } else { standby.stop() }
        })
    }
}

/// Клавиатуры ещё нет в списке: строка целиком ведёт в первые шаги.
private struct KeyboardInvitation: View {
    /// Была и пропала: новичком человека встречать нельзя.
    let isLost: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CardLink(title: L("standby.title"), icon: IconTile(symbol: "keyboard.fill", color: DS.Tile.keyboard),
                     subtitle: isLost ? L("setup.card.lost") : L("setup.card.subtitle"))
                .glassSurface(interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.keyboard")
    }
}

// MARK: - Сообщения

/// Короткое сообщение над кнопкой записи.
private struct NoticePill: View {
    let text: String
    let symbol: String
    let tint: Color

    var body: some View {
        Label {
            Text(text)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, DS.Spacing.l)
        .frame(minHeight: 40)
        .glassCapsule()
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
        .accessibilityIdentifier("home.notice")
    }
}

/// Движок не готов: модель качается, нет ключа, не поддерживается. Короткую
/// подготовку не показываем, иначе сообщение мигало бы на каждом запуске.
private struct EngineNotice: View {
    @EnvironmentObject private var engine: ActiveEngine
    let openSettings: () -> Void
    @State private var isSlow = false

    var body: some View {
        ZStack {
            switch engine.readiness {
            case .ready:
                EmptyView()
            case .preparing:
                if isSlow { NoticePill(text: L("common.preparing"), symbol: "hourglass", tint: DS.accentText) }
            case .downloading(let progress):
                ProgressView(value: progress) { Text(L("common.downloading")).font(.footnote) }
                    .tint(DS.accent)
            case .needsDownload:
                button(L("error.modelNotDownloaded"), "arrow.down.circle.fill")
            case .needsAPIKey:
                button(L("error.noAPIKey"), "key.fill")
            case .unsupported(let reason), .failed(let reason):
                button(reason, "exclamationmark.triangle.fill")
            }
        }
        .task(id: engine.readiness) {
            isSlow = false
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            isSlow = true
        }
    }

    private func button(_ text: String, _ symbol: String) -> some View {
        Button(action: openSettings) { NoticePill(text: text, symbol: symbol, tint: DS.Tone.warning) }
            .buttonStyle(.plain)
    }
}
