import SwiftUI

/// Как диктовать, не открывая DOKA: кнопка действия, Пункт управления, Siri.
/// Назначить команду за человека iOS не даёт, поэтому здесь шаги.
struct QuickStartView: View {
    private static let shortcuts = URL(string: "shortcuts://")!

    var body: some View {
        CardScroll {
            Text(L("quickStart.intro"))
                .foregroundStyle(.secondary)
                .padding(.horizontal, DS.Spacing.cardPadding)
                .padding(.bottom, DS.Spacing.s)
            guide(L("quickStart.action.title"), symbol: "button.horizontal.top.press.fill", color: DS.Tile.dictionary,
                  note: L("quickStart.action.note"),
                  steps: [L("quickStart.action.step1"), L("quickStart.action.step2"), L("quickStart.action.step3")])
            guide(L("quickStart.control.title"), symbol: "switch.2", color: DS.Tile.dashboard,
                  note: L("quickStart.control.note"),
                  steps: [L("quickStart.control.step1"), L("quickStart.control.step2"), L("quickStart.control.step3")])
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

    private func guide(_ title: String, symbol: String, color: Color, note: String, steps: [String]) -> some View {
        Card(footer: note) {
            CardRow(title: title, icon: IconTile(symbol: symbol, color: color)) { EmptyView() }
            // Цифра под серединой плитки, текст на одной линии с заголовком.
            NumberedSteps(steps: steps, numberWidth: 30, spacing: DS.Spacing.m)
                .padding(.horizontal, DS.Spacing.cardPadding)
                .padding(.bottom, DS.Spacing.m)
        }
    }
}
