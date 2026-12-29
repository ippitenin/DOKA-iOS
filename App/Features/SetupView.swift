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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.stack) {
                    header
                    steps
                    tryIt
                }
                .padding(.horizontal, DS.Spacing.screen)
                .padding(.bottom, DS.Spacing.xl)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                // Пока открыта клавиатура, кнопка накрывала бы поле пробы.
                if setup.isComplete, !isTrying {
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
            Text(L("setup.title"))
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text(L("setup.subtitle"))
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
            StepRow(done: setup.keyboardReady, title: L("setup.keyboard.title"),
                    subtitle: setup.keyboardAdded ? L("setup.keyboard.open") : L("setup.keyboard.subtitle")) {
                Button(L("common.openSettings")) { SystemSettings.open() }
                    .dsProminentButton()
                    .controlSize(.small)
            }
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
