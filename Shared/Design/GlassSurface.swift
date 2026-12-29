import SwiftUI

extension View {
    /// Всё стекло приложения идёт через этот модификатор: Liquid Glass, а при
    /// «Понижении прозрачности» непрозрачная карточка.
    func glassSurface(interactive: Bool = false) -> some View {
        modifier(GlassSurfaceModifier(shape: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous),
                                      interactive: interactive))
    }

    /// То же стекло капсулой.
    func glassCapsule(interactive: Bool = false) -> some View {
        modifier(GlassSurfaceModifier(shape: Capsule(style: .continuous), interactive: interactive))
    }

    /// Лента стеклянных карточек рисуется одним проходом. `spacing: 0`, чтобы
    /// соседние карточки не сливались.
    func glassGroup() -> some View {
        GlassEffectContainer(spacing: 0) { self }
    }
}

private struct GlassSurfaceModifier<Surface: InsettableShape>: ViewModifier {
    let shape: Surface
    let interactive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(Color(uiColor: .secondarySystemBackground), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.12)))
        } else {
            content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        }
    }
}
