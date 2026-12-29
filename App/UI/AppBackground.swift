import SwiftUI

/// Фон экранов: глубокий сине-фиолетовый перелив и персиковое свечение из
/// правого нижнего угла. Палитра и дрейф из Mac-версии (`MeshBackground`), но
/// основа непрозрачная, а свечения нарисованы градиентом: размытие на весь
/// экран телефону дорого.
struct AppBackground: View {
    /// Дрейф идёт, только пока экран виден и энергосбережение выключено.
    var isAnimated = true

    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var paused: Bool { !isAnimated || reduceMotion || lowPower || scenePhase != .active }

    var body: some View {
        if reduceTransparency {
            DS.backdrop(for: scheme)
        } else {
            ZStack {
                DS.backdrop(for: scheme)
                // Полный круг дрейфа длится полторы минуты, чаще кадры не нужны.
                TimelineView(.animation(minimumInterval: 1 / 8, paused: paused)) { context in
                    MeshGradient(width: 3, height: 3, points: Self.drift(context.date.timeIntervalSinceReferenceDate),
                                 colors: DS.meshColors(for: scheme))
                }
                EdgeGlow()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
                .receive(on: DispatchQueue.main)) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }

    /// Углы закреплены, точки на краях скользят вдоль края, центр гуляет.
    private static func drift(_ time: TimeInterval) -> [SIMD2<Float>] {
        let s = Float(sin(time * 0.07))
        let c = Float(cos(time * 0.05))
        return [
            [0, 0], [0.5 + 0.08 * s, 0], [1, 0],
            [0, 0.5 + 0.06 * c], [0.5 + 0.12 * s, 0.5 + 0.12 * c], [1, 0.5 - 0.06 * s],
            [0, 1], [0.5 - 0.08 * c, 1], [1, 1]
        ]
    }
}

/// Большое пятно с горячей сердцевиной справа внизу и слабый отклик слева вверху.
private struct EdgeGlow: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let side = max(geo.size.width, geo.size.height)
            let dark = scheme == .dark
            ZStack {
                spot(UnitPoint(x: 1.05, y: 1.02), radius: side * 0.62, opacity: dark ? 0.52 : 0.42)
                spot(UnitPoint(x: 1.10, y: 1.06), radius: side * 0.32, opacity: dark ? 0.42 : 0.30)
                spot(UnitPoint(x: -0.10, y: -0.04), radius: side * 0.34, opacity: dark ? 0.13 : 0.14)
            }
        }
        .allowsHitTesting(false)
    }

    private func spot(_ center: UnitPoint, radius: CGFloat, opacity: Double) -> some View {
        RadialGradient(stops: [
            .init(color: DS.glow.opacity(opacity), location: 0),
            .init(color: DS.glow.opacity(opacity * 0.55), location: 0.35),
            .init(color: DS.glow.opacity(opacity * 0.16), location: 0.70),
            .init(color: DS.glow.opacity(0), location: 1)
        ], center: center, startRadius: 0, endRadius: radius)
    }
}

extension View {
    /// Экран на фирменном фоне: списки и формы внутри становятся прозрачными,
    /// края прокрутки мягкими.
    func dsScreen() -> some View { modifier(ScreenModifier()) }
}

extension View {
    /// Крупный текст тает, заходя под шапку: сквозь размытие он спорил бы с
    /// заголовком экрана.
    func fadesUnderTitle() -> some View {
        visualEffect { content, proxy in
            let top = proxy.frame(in: .scrollView(axis: .vertical)).minY
            // Гаснет на своей высоте: у двух строк нижняя видна дольше.
            return content.opacity(Double(min(1, max(0, 1 + top / max(28, proxy.size.height)))))
        }
    }
}

private struct ScreenModifier: ViewModifier {
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            // Содержимое плавно уходит в размытие под шапкой и над панелью
            // вкладок. Сама iOS выбирала здесь жёсткий край с чертой.
            .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
            .background { AppBackground(isAnimated: visible).ignoresSafeArea() }
            .onAppear { visible = true }
            .onDisappear { visible = false }
    }
}
