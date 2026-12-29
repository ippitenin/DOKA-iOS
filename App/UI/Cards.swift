import SwiftUI

/// Группа строк на стеклянной карточке, роль `Section` в форме.
struct Card<Content: View>: View {
    var header: String?
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            if let header {
                Text(header)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, DS.Spacing.cardPadding)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.vertical, DS.Spacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassSurface()
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, DS.Spacing.cardPadding)
            }
        }
    }
}

extension Card {
    /// Начало текста после плитки: поле, плитка, промежуток.
    static var textEdge: CGFloat { DS.Spacing.cardPadding + 30 + DS.Spacing.m }
}

/// Прокрутка карточек с полями экрана.
struct CardScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.stack) { content }
                // Без карточек прокрутка сжалась бы в полоску вместе с фоном.
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DS.Spacing.screen)
                .padding(.vertical, DS.Spacing.s)
        }
        .scrollIndicators(.hidden)
        .dsScreen()
    }
}

/// Черта между строками карточки.
struct CardDivider: View {
    /// Отступ слева под плитку-иконку.
    var leading: CGFloat = DS.Spacing.cardPadding

    var body: some View {
        Divider()
            .opacity(0.6)
            .padding(.leading, leading)
            .padding(.trailing, DS.Spacing.cardPadding)
    }
}

/// Строка «подпись слева, управление справа». Пояснение прячется за «вопросик»,
/// подписи под переключателями захламляют форму.
struct CardRow<Control: View>: View {
    let title: String
    var icon: IconTile?
    var subtitle: String?
    var help: String?
    @ViewBuilder var control: Control
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            // На самых крупных шрифтах место нужнее словам, иначе они рвутся.
            if !typeSize.isAccessibilitySize { icon }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: DS.Spacing.s) {
                    Text(title).fixedSize(horizontal: false, vertical: true)
                    if let help { HelpBubble(text: help) }
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: DS.Spacing.s)
            control
        }
        .padding(.horizontal, DS.Spacing.cardPadding)
        .padding(.vertical, DS.Spacing.s)
        .frame(minHeight: subtitle == nil ? 52 : 64)
    }
}

/// Переключатель строкой: вся строка, включая подпись, одна цель для VoiceOver.
struct CardToggle: View {
    let title: String
    var icon: IconTile?
    var help: String?
    @Binding var isOn: Bool

    var body: some View {
        CardRow(title: title, icon: icon, help: help) {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .tint(DS.accent)
        }
    }
}

/// Содержимое строки-перехода: значение серым и шеврон.
struct CardLink: View {
    let title: String
    var icon: IconTile?
    var subtitle: String?
    var value: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Рядом с крупной подписью значению тесно, тогда оно встаёт под неё.
    private var isStacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        CardRow(title: title, icon: icon, subtitle: subtitle ?? (isStacked ? value : nil)) {
            HStack(spacing: DS.Spacing.s) {
                if let value, !isStacked {
                    Text(value)
                        .foregroundStyle(.secondary)
                        // Переносится подпись, значение остаётся целым.
                        .fixedSize()
                }
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
    }
}

/// «Вопросик» с пояснением.
struct HelpBubble: View {
    let text: String
    @State private var isShown = false

    var body: some View {
        Button { isShown = true } label: {
            Image(systemName: "questionmark.circle")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .contentShape(Circle().inset(by: -12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("common.help"))
        .popover(isPresented: $isShown) {
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .padding(DS.Spacing.cardPadding)
                .frame(width: 290, alignment: .leading)
                .presentationCompactAdaptation(.popover)
        }
    }
}
