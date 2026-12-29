import SwiftUI

extension View {
    /// Строка системного списка в тон стеклянным карточкам. Настоящее стекло в
    /// сгруппированном списке не работает: свайпы и разделители рисует система.
    func dsListRow() -> some View {
        listRowBackground(ListRowFill())
            .listRowSeparatorTint(Color.primary.opacity(0.12))
    }

    /// Стеклянная карточка строкой списка: со свайпами, но без подложки.
    func dsCardRow() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            // Поля экрана даёт сам сгруппированный список.
            .listRowInsets(EdgeInsets(top: DS.Spacing.xs, leading: 0, bottom: DS.Spacing.xs, trailing: 0))
    }
}

private struct ListRowFill: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            Color(uiColor: .secondarySystemBackground)
        } else {
            Color.white.opacity(scheme == .dark ? 0.08 : 0.62)
        }
    }
}

/// Подпись и значение: сведения о записи, о системе.
struct DetailRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.m) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: DS.Spacing.s)
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .padding(.horizontal, DS.Spacing.cardPadding)
        .padding(.vertical, DS.Spacing.m)
        .accessibilityElement(children: .combine)
    }
}
