import SwiftUI

/// Первые шаги: микрофон, клавиатура, дежурство и проба. Открывается сама при
/// первом запуске, потом из карточки на главной и из настроек.
struct SetupView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var standby: StandbyController
    @ObservedObject private var setup = SetupStatus.shared
    @Environment(\.dismiss) private var dismiss
    @State private var sample = ""
    @FocusState private var isTrying: Bool
    private static let field = "try"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Spacing.stack) {
                        header
                        steps
                        tryIt.id(Self.field)
                        guide
                    }
                    .padding(.horizontal, DS.Spacing.screen)
                    .padding(.bottom, DS.Spacing.xl)
                }
                .task(id: isTrying) {
                    // Клавиатура выезжает треть секунды, до того страница
                    // подъехала бы под неё.
                    guard isTrying, (try? await Task.sleep(for: .milliseconds(350))) != nil else { return }
                    withAnimation(DS.Anim.section) { proxy.scrollTo(Self.field, anchor: .bottom) }
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaBar(edge: .bottom) {
                // Пока открыта клавиатура, кнопка накрывала бы поле пробы.
                if setup.keyboard == .ready, setup.microphoneGranted, !isTrying {
                    Button { dismiss() } label: { Text(L("common.done")).frame(maxWidth: .infinity) }
                        .dsProminentButton()
                        .padding(.horizontal, DS.Spacing.screen)
                        .padding(.bottom, DS.Spacing.s)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(setup.isComplete ? L("common.done") : L("setup.later")) { dismiss() }
                }
            }
            .dsScreen()
        }
    }

    private var header: some View {
        VStack(spacing: DS.Spacing.s) {
            DokaBrandLogo(size: 84)
                .padding(.bottom, DS.Spacing.s)
            Text(setup.keyboard == .lost ? L("setup.lost.title") : L("setup.title"))
                .font(.title.bold())
                .multilineTextAlignment(.center)
                .fadesUnderTitle()
            Text(setup.keyboard == .lost ? L("setup.lost.subtitle") : L("setup.subtitle"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, DS.Spacing.s)
    }

    private var steps: some View {
        Card {
            StepRow(done: setup.microphoneGranted, title: L("setup.microphone.title"),
                    subtitle: L("setup.microphone.subtitle")) {
                Button(setup.microphone == .denied ? L("common.openSettings") : L("setup.allow")) {
                    if setup.microphone == .denied { SystemSettings.open() } else { Task { await setup.requestMicrophone() } }
                }
                .dsProminentButton()
                .controlSize(.small)
            }
            CardDivider()
            keyboard
            CardDivider()
            StepRow(done: settings.keepAlive, title: L("setup.standby.title"), subtitle: L("setup.standby.subtitle")) {
                Button(L("setup.standby.turnOn")) {
                    settings.keepAlive = true
                    standby.resume()
                }
                .dsProminentButton()
                .controlSize(.small)
                .disabled(!setup.microphoneGranted)
            }
        }
    }

    @ViewBuilder
    private var keyboard: some View {
        if setup.keyboardAdded {
            StepRow(done: setup.keyboard == .ready, title: L("setup.keyboard.title"),
                    subtitle: setup.keyboard == .ready ? L("setup.keyboard.subtitle") : L("setup.keyboard.check")) {
                ButtonRow {
                    Button(L("setup.keyboard.try")) { isTrying = true }
                        .dsProminentButton()
                        .accessibilityIdentifier("setup.tryButton")
                    Button(L("tab.settings")) { SystemSettings.open() }
                        .dsSecondaryButton()
                }
                .controlSize(.small)
            }
        } else {
            StepRow(done: false, title: L("setup.keyboard.title"),
                    subtitle: setup.keyboard == .lost ? L("setup.lost.note") : L("setup.keyboard.subtitle"),
                    steps: [L("setup.keyboard.step1"), L("setup.keyboard.step2"), L("setup.keyboard.step3")]) {
                Button(L("common.openSettings")) { SystemSettings.open() }
                    .dsProminentButton()
                    .controlSize(.small)
                    .accessibilityIdentifier("setup.openSettings")
            }
        }
    }

    private var guide: some View {
        Card {
            NavigationLink { GuideView(opensSetup: false) } label: {
                CardLink(title: L("guide.title"), icon: IconTile(symbol: "questionmark", color: DS.accent))
            }
            .dsPressable()
            .accessibilityIdentifier("setup.guide")
        }
    }

    private var tryIt: some View {
        Card(header: L("setup.try.title"), footer: L("setup.try.help")) {
            TextField(L("setup.try.placeholder"), text: $sample, axis: .vertical)
                .lineLimit(2...5)
                .focused($isTrying)
                .accessibilityIdentifier("setup.try")
                .padding(.horizontal, DS.Spacing.cardPadding)
                .padding(.vertical, DS.Spacing.m)
        }
    }
}
