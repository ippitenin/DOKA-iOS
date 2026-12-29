import SwiftUI
import UIKit

/// Цветной логотип DOKA, плитка со скруглением как у иконки приложения.
struct DokaBrandLogo: View {
    var size: CGFloat = 120

    var body: some View {
        Image("LogoDoka")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
            .shadow(color: .black.opacity(0.28), radius: size * 0.16, y: size * 0.07)
            .accessibilityHidden(true)
    }
}

/// Цветная плитка с белым символом, как у разделов Mac-версии.
struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 30

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        shape
            .fill(LinearGradient(colors: [color.opacity(0.85), color], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 0.5))
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .medium))
                    .foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.8)],
                                                    startPoint: .top, endPoint: .bottom))
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// «Скопировать» с подтверждением: полторы секунды показывает «Скопировано».
/// Место занято под самую длинную из двух подписей, поэтому кнопка не дёргается.
struct CopyButton: View {
    /// Собирается по нажатию: у длинной расшифровки это заметная работа.
    private let text: () -> String
    @State private var copies = 0
    @State private var copied = false

    init(text: @autoclosure @escaping () -> String) { self.text = text }

    var body: some View {
        Button {
            UIPasteboard.general.string = text()
            Haptics.play(.success)
            copies += 1
            copied = true
        } label: {
            ZStack(alignment: .trailing) {
                label(L("common.copy"), "doc.on.doc", DS.accentText).opacity(copied ? 0 : 1)
                label(L("common.copied"), "checkmark", DS.Tone.readyText).opacity(copied ? 1 : 0)
            }
            .contentShape(Rectangle().inset(by: -DS.Spacing.m))
        }
        .buttonStyle(.plain)
        .animation(DS.Anim.control, value: copied)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(copied ? L("common.copied") : L("common.copy"))
        .accessibilityIdentifier("copy")
        .task(id: copies) {
            guard copies > 0 else { return }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            copied = false
        }
    }

    private func label(_ title: String, _ symbol: String, _ color: Color) -> some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(color)
            .fixedSize()
    }
}

/// Пустой экран: дышащий символ и одна фраза.
struct EmptyState: View {
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: DS.Spacing.l) {
            Image(systemName: symbol)
                .font(.system(size: 40))
                .foregroundStyle(DS.accent.opacity(0.8))
                .symbolEffect(.breathe)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, DS.Spacing.xxl)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Кнопки в ряд, а если крупному шрифту тесно, столбиком: иначе слова рвались бы
/// посередине.
struct ButtonRow<Buttons: View>: View {
    @ViewBuilder var buttons: Buttons

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Spacing.s) { buttons }.fixedSize()
            VStack(alignment: .leading, spacing: DS.Spacing.s) { buttons }
        }
    }
}

/// Шаг настройки: статус, что сделать и кнопка, пока не сделано.
struct StepRow<Actions: View>: View {
    let done: Bool
    let title: String
    let subtitle: String
    /// Что нажать по порядку, видно до выполнения.
    var steps: [String] = []
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.m) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(done ? AnyShapeStyle(DS.Tone.ready) : AnyShapeStyle(.tertiary))
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(title).font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !done {
                    if !steps.isEmpty { NumberedSteps(steps: steps).padding(.top, DS.Spacing.xs) }
                    actions.padding(.top, DS.Spacing.s)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.cardPadding)
        .animation(DS.Anim.section, value: done)
    }
}

/// Действия по порядку: цифра кораллом, текст рядом.
struct NumberedSteps: View {
    let steps: [String]
    var spacing: CGFloat = DS.Spacing.s
    var font: Font = .subheadline

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: spacing) {
                    Text("\(index + 1)")
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(DS.accentText)
                        .frame(minWidth: 14)
                    Text(step).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(font)
    }
}
