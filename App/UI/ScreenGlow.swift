import SwiftUI

/// Тёплая подсветка нижнего края во время записи, стиль «Аврора» с Mac. Ярче
/// всего под капелькой, к углам спадает. Дышит от голоса, без вспышек.
struct ScreenGlow: View {
    let level: () -> Double

    @State private var envelope = Envelope()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Быстрый подъём, медленный спад.
    private final class Envelope {
        private(set) var value: Double = 0
        func follow(_ target: Double) -> Double {
            value = value.envelope(toward: target, attack: 0.25, release: 0.08)
            return value
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            let voice = reduceMotion ? 0.35 : envelope.follow(min(max(level(), 0), 1))
            let breath = 0.5 + 0.5 * sin(time * 0.8)
            GeometryReader { geo in
                let width = geo.size.width
                let height = geo.size.height
                let shift = CGFloat(sin(time * 0.13)) * width * 0.03
                ZStack {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0.55 - 0.15 * voice),
                        .init(color: DS.ScreenGlow.peach.opacity(0.20), location: 0.82),
                        .init(color: DS.ScreenGlow.amber.opacity(0.46), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                    orb(DS.ScreenGlow.amber, 0.55, x: width * 0.5 + shift, y: height, radius: width * (0.62 + 0.2 * voice))
                    orb(DS.ScreenGlow.peach, 0.34, x: width * 0.12 - shift, y: height, radius: width * 0.5)
                    orb(DS.ScreenGlow.coral, 0.30, x: width * 0.88 - shift, y: height, radius: width * 0.5)
                }
            }
            .opacity(min(1, 0.42 + 0.5 * pow(voice, 0.7) + 0.05 * breath))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func orb(_ color: Color, _ peak: Double, x: CGFloat, y: CGFloat, radius: CGFloat) -> some View {
        RadialGradient(colors: [color.opacity(peak), color.opacity(peak * 0.4), color.opacity(0)],
                       center: .center, startRadius: 0, endRadius: radius)
            .frame(width: radius * 2, height: radius * 2)
            .position(x: x, y: y)
    }
}
