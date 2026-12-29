import SwiftUI

extension View {
    /// Главная кнопка: сплошная капсула фирменного коралла. Стекло сюда не
    /// годится: оно подмешивает к оттенку фон, и коралл мутнеет.
    func dsProminentButton() -> some View { buttonStyle(DSCapsuleButtonStyle(kind: .prominent)) }

    /// Вторая кнопка в ряду, той же высоты.
    func dsSecondaryButton() -> some View { buttonStyle(DSCapsuleButtonStyle(kind: .secondary)) }

    /// Нажатие без подложки: карточка или строка целиком.
    func dsPressable() -> some View { buttonStyle(DSPressableStyle()) }
}

/// Капсульные кнопки одной метрики. `.controlSize(.small)` ниже на вид, а
/// область касания остаётся полной.
struct DSCapsuleButtonStyle: ButtonStyle {
    enum Kind { case prominent, secondary }
    let kind: Kind

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize

    private var compact: Bool { controlSize == .small || controlSize == .mini }

    func makeBody(configuration: Configuration) -> some View {
        let shape = Capsule(style: .continuous)
        configuration.label
            .font(compact ? .subheadline.weight(.medium) : .body.weight(.semibold))
            .foregroundStyle(foreground(configuration.role))
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 7 : 12)
            .background(shape.fill(fill).brightness(configuration.isPressed ? -0.08 : 0))
            .overlay(shape.strokeBorder(stroke, lineWidth: kind == .prominent ? 0.5 : 1))
            .contentShape(shape.inset(by: compact ? -6 : 0))
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(DS.Anim.control, value: configuration.isPressed)
    }

    private var fill: Color { kind == .prominent ? DS.accent : Color.primary.opacity(0.08) }
    private var stroke: Color { kind == .prominent ? .white.opacity(0.18) : Color.primary.opacity(0.10) }

    private func foreground(_ role: ButtonRole?) -> Color {
        switch kind {
        case .prominent: return .white
        case .secondary: return role == .destructive ? DS.Tone.danger : .primary
        }
    }
}

struct DSPressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(DS.Anim.control, value: configuration.isPressed)
    }
}
