import SwiftUI

/// Как диктовать, не открывая DOKA: кнопка действия, Пункт управления, Siri.
/// Назначить команду за человека iOS не даёт, поэтому здесь шаги.
struct QuickStartView: View {
    private static let shortcuts = URL(string: "shortcuts://")!
    /// Черта под текстом: поле карточки, плитка и просвет.
    private static let textEdge = DS.Spacing.cardPadding + 30 + DS.Spacing.m

    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        CardScroll {
            Text(L("quickStart.intro"))
                .foregroundStyle(.secondary)
                .padding(.horizontal, DS.Spacing.cardPadding)
                .padding(.bottom, DS.Spacing.s)
            actionButton
            destinations
            Card(footer: L("quickStart.pause.note")) {
                CardToggle(title: L("quickStart.pause.title"), icon: IconTile(symbol: "stopwatch.fill", color: DS.Tile.sound),
                           isOn: $settings.stopsOnPause)
                    .accessibilityIdentifier("quickStart.pause")
            }
            Card(footer: L("quickStart.control.note")) {
                CardRow(title: L("quickStart.control.title"), icon: IconTile(symbol: "switch.2", color: DS.Tile.dashboard)) { EmptyView() }
                    .accessibilityIdentifier("quickStart.control")
                steps([L("quickStart.control.step1"), L("quickStart.control.step2"), L("quickStart.control.step3")])
            }
            Card(footer: L("quickStart.shortcuts.note")) {
                Link(destination: Self.shortcuts) {
                    CardLink(title: L("quickStart.shortcuts.title"),
                             icon: IconTile(symbol: "waveform", color: DS.Tile.files), subtitle: L("quickStart.shortcuts.open"))
                }
                .dsPressable()
            }
        }
        .navigationTitle(L("quickStart.title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var actionButton: some View {
        Card(footer: L("quickStart.action.note")) {
            CardRow(title: L("quickStart.action.title"),
                    icon: IconTile(symbol: "button.horizontal.top.press.fill", color: DS.Tile.dictionary)) { EmptyView() }
            if let file = DictationShortcut.file {
                steps([L("quickStart.action.step1"), L("quickStart.action.step2"), L("quickStart.action.step3")])
                ShareLink(item: file) { Text(L("quickStart.action.add")).frame(maxWidth: .infinity) }
                    .dsProminentButton()
                    .padding(.horizontal, DS.Spacing.cardPadding)
                    .padding(.bottom, DS.Spacing.m)
                    .accessibilityIdentifier("quickStart.add")
            } else {
                // Готовой команды в сборке нет, её собирают руками.
                steps([L("quickStart.manual.step1"), L("quickStart.manual.step2"), L("quickStart.action.step2"), L("quickStart.action.step3")])
            }
        }
    }

    /// Куда денется текст: от открытой клавиатуры зависит последний шаг.
    private var destinations: some View {
        Card(header: L("quickStart.where.title"), footer: L("quickStart.where.note")) {
            CardRow(title: L("quickStart.where.doka"), icon: IconTile(symbol: "keyboard.fill", color: DS.Tile.keyboard),
                    subtitle: L("quickStart.where.doka.note")) { EmptyView() }
                .accessibilityIdentifier("quickStart.where")
            CardDivider(leading: Self.textEdge)
            CardRow(title: L("quickStart.where.other"), icon: IconTile(symbol: "globe", color: DS.Tile.history),
                    subtitle: L("quickStart.where.other.note")) { EmptyView() }
            CardDivider(leading: Self.textEdge)
            CardRow(title: L("quickStart.where.none"), icon: IconTile(symbol: "doc.on.clipboard.fill", color: DS.Tile.service),
                    subtitle: L("quickStart.where.none.note")) { EmptyView() }
        }
    }

    /// Цифра под серединой плитки, текст на одной линии с заголовком.
    private func steps(_ steps: [String]) -> some View {
        NumberedSteps(steps: steps, numberWidth: 30, spacing: DS.Spacing.m)
            .padding(.horizontal, DS.Spacing.cardPadding)
            .padding(.bottom, DS.Spacing.m)
    }
}

/// Быстрая команда «Диктовка DOKA»: «Диктовать», потом «Скопировать в буфер
/// обмена». Своими силами DOKA из фона буфер не достаёт. Файл собирает и
/// подписывает `scripts/make-shortcut.sh`, у каждой сборки он свой: внутри
/// записан идентификатор приложения.
enum DictationShortcut {
    static let file = Bundle.main.url(forResource: L("quickStart.shortcutFile"), withExtension: "shortcut",
                                      subdirectory: "Shortcuts/\(Bundle.main.bundleIdentifier ?? "")")
}
