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
struct CopyButton: View {
    let text: String
    @State private var copies = 0
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            copies += 1
            copied = true
        } label: {
            Label(copied ? L("common.copied") : L("common.copy"),
                  systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(copied ? DS.Tone.ready : DS.accentText)
                .contentTransition(.symbolEffect(.replace))
                .contentShape(Rectangle().inset(by: -10))
        }
        .buttonStyle(.plain)
        .animation(DS.Anim.control, value: copied)
        .sensoryFeedback(.success, trigger: copies)
        .task(id: copies) {
            guard copies > 0 else { return }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            copied = false
        }
    }
}

/// Пустой экран: дышащий символ и одна фраза.
struct EmptyState: View {
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 40))
                .foregroundStyle(DS.accent.opacity(0.8))
                .symbolEffect(.breathe)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Шаг настройки: статус, что сделать и кнопка, пока не сделано.
struct StepRow<Actions: View>: View {
    let done: Bool
    let title: String
    let subtitle: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(done ? AnyShapeStyle(DS.Tone.ready) : AnyShapeStyle(.tertiary))
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !done { actions.padding(.top, 8) }
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.cardPadding)
        .animation(DS.Anim.section, value: done)
    }
}
