import SwiftUI

/// Форма стеклянной поверхности: скруглённый прямоугольник или капсула.
struct GlassSurfaceShape: InsettableShape {
    enum Kind: Equatable {
        case rounded(CGFloat)
        case capsule
    }

    var kind: Kind
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let inset = rect.insetBy(dx: insetAmount, dy: insetAmount)
        switch kind {
        case .rounded(let radius):
            return RoundedRectangle(cornerRadius: max(0, radius - insetAmount), style: .continuous).path(in: inset)
        case .capsule:
            return Capsule(style: .continuous).path(in: inset)
        }
    }

    func inset(by amount: CGFloat) -> GlassSurfaceShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

extension View {
    /// Всё стекло приложения идёт через этот модификатор: Liquid Glass, а при
    /// «Понижении прозрачности» непрозрачная карточка.
    func glassSurface(radius: CGFloat = DS.Radius.card, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassSurfaceModifier(shape: GlassSurfaceShape(kind: .rounded(radius)), tint: tint, interactive: interactive))
    }

    /// То же стекло капсулой.
    func glassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassSurfaceModifier(shape: GlassSurfaceShape(kind: .capsule), tint: tint, interactive: interactive))
    }

    /// Лента стеклянных карточек рисуется одним проходом. `spacing: 0`, чтобы
    /// соседние карточки не сливались.
    func glassGroup() -> some View {
        GlassEffectContainer(spacing: 0) { self }
    }
}

private struct GlassSurfaceModifier: ViewModifier {
    let shape: GlassSurfaceShape
    let tint: Color?
    let interactive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background((tint ?? .clear).opacity(tint == nil ? 0 : 0.22), in: shape)
                .background(Color(uiColor: .secondarySystemBackground), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.12)))
        } else {
            content.glassEffect(glass, in: shape)
        }
    }

    private var glass: Glass {
        var glass: Glass = .regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }
}
