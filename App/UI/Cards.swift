import SwiftUI

/// Группа строк на стеклянной карточке, роль `Section` в форме.
struct Card<Content: View>: View {
    var header: String?
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let header {
                Text(header)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, DS.Spacing.cardPadding)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.vertical, 4)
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

/// Прокрутка карточек с полями экрана.
struct CardScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.stack) { content }
                .padding(.horizontal, DS.Spacing.screen)
                .padding(.vertical, 8)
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

    var body: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                    if let help { HelpBubble(text: help) }
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            control
        }
        .padding(.horizontal, DS.Spacing.cardPadding)
        .padding(.vertical, 8)
        .frame(minHeight: 52)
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
    var value: String?

    var body: some View {
        CardRow(title: title, icon: icon) {
            HStack(spacing: 8) {
                if let value {
                    Text(value)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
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
