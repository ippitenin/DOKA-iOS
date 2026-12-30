import SwiftUI

/// Шейдеры `AuroraDrop.metal`. У приложения и клавиатуры они свои, каждый лежит
/// в своём бандле.
private enum DropShaders {
    private static let library = ShaderLibrary.default

    static func wave(size: CGSize, phase: Double, level: Float) -> Shader {
        library.dokaDropWave(.float2(size), .float(phase), .float(level),
                             .color(DS.accent), .color(DS.glow), .color(DS.Aurora.indigo),
                             .color(DS.Aurora.waveHighlight))
    }

    static func dots(size: CGSize, time: Double, appear: Double) -> Shader {
        library.dokaDropDots(.float2(size), .float(time), .float(appear),
                             .color(DS.Tone.transcribing), .color(DS.Aurora.indigo), .color(DS.Aurora.dotHighlight))
    }

    /// Последние три нуля выключают «живую» кромку стиля «Мини» с Mac.
    static func glass(size: CGSize, phase: Double, level: Float, refraction: CGFloat) -> Shader {
        library.dokaDropGlass(.float2(size), .float(refraction),
                              .float(0.42 + 0.28 * min(max(level, 0), 1)), .float(1.2),
                              .color(DS.glow), .color(DS.Aurora.indigo),
                              .float(phase), .float(0), .float(0), .float(0))
    }
}

/// Фаза волны и пружины капельки. Класс, потому что числа меняются на каждом
/// кадре внутри `TimelineView`, а менять `@State` прямо в `body` нельзя.
/// Пружины и скорости из Mac-версии (`DropMotion`).
@MainActor
final class DropMotion {
    private(set) var phase: Double = 0
    private(set) var width: Double = 0
    /// Появление точек распознавания, 0…1.
    private(set) var dots: Double = 0
    private var velocity: Double = 0
    private var last: Date?

    private static let stiffness: Double = 400
    private static let damping: Double = 18
    /// Фазу держим малым числом, чтобы точности `Float` в шейдере хватало.
    private static let phaseWrap: Double = 2 * .pi * 10

    func advance(to date: Date, level: Double, targetWidth: Double, transcribing: Bool, animated: Bool) {
        defer { last = date }
        guard animated, width > 0 else {
            width = targetWidth
            dots = transcribing ? 1 : 0
            return
        }
        guard let last else { return }
        // После паузы кадр бывает длинным, пружина от него взорвалась бы.
        let dt = min(max(date.timeIntervalSince(last), 0), 0.05)
        guard dt > 0 else { return }
        // В тишине волна спокойна, на голосе бежит вдвое-втрое быстрее.
        phase = (phase + (2.375 + 11.4 * min(1, 0.4 * level)) * dt).truncatingRemainder(dividingBy: Self.phaseWrap)
        velocity += ((targetWidth - width) * Self.stiffness - velocity * Self.damping) * dt
        width += velocity * dt
        dots += ((transcribing ? 1 : 0) - dots) * min(1, dt * 7)
    }
}

/// Капелька записи: космическая подложка, волна от голоса и стеклянная кромка.
/// На распознавании стягивается в круг с кольцом светящихся капель.
///
/// Уровень читается замыканием на каждом кадре: в приложении он приходит от
/// рекордера, в клавиатуре из общей памяти, и перерисовывать ради него весь
/// экран незачем.
struct RecordingDrop: View {
    enum Phase: Equatable { case recording, transcribing }

    let phase: Phase
    /// Капсула во время записи.
    let size: CGSize
    var halo = true
    let level: () -> Double

    @State private var motion = DropMotion()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Волна рисуется крупнее капсулы и обрезается ею, свет «забегает» за край.
    private static let overscan: CGFloat = 1.18
    private static let refraction: CGFloat = 6

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let level = min(max(level(), 0), 1)
            let transcribing = phase == .transcribing
            let _ = motion.advance(to: context.date, level: level,
                                   targetWidth: transcribing ? size.height : size.width,
                                   transcribing: transcribing, animated: !reduceMotion)
            let capsule = CGSize(width: max(motion.width, size.height), height: size.height)
            ZStack {
                if halo { glow(capsule, level: level, transcribing: transcribing) }
                PlainDrop(size: capsule, level: level, pulse: transcribing ? sin(motion.phase) : nil)
                surface(capsule, level: level, transcribing: transcribing)
            }
            .frame(width: size.width, height: size.height)
        }
        .accessibilityHidden(true)
    }

    private func surface(_ capsule: CGSize, level: Double, transcribing: Bool) -> some View {
        let field = CGSize(width: capsule.width * Self.overscan, height: capsule.height * Self.overscan)
        let shader = transcribing
            ? DropShaders.dots(size: field, time: motion.phase, appear: motion.dots)
            : DropShaders.wave(size: field, phase: motion.phase, level: Float(level))
        return ZStack {
            Capsule(style: .continuous)
                .fill(LinearGradient(colors: DS.Aurora.cosmic, startPoint: .topLeading, endPoint: .bottomTrailing))
            Rectangle()
                .fill(.white)
                .colorEffect(shader)
                .frame(width: field.width, height: field.height)
        }
        .frame(width: capsule.width, height: capsule.height)
        .clipShape(Capsule(style: .continuous))
        .layerEffect(DropShaders.glass(size: capsule, phase: motion.phase, level: Float(level),
                                       refraction: Self.refraction),
                     maxSampleOffset: CGSize(width: Self.refraction * 3, height: Self.refraction * 3))
        // Преломление уводит сэмплы за край, без второй обрезки вокруг капсулы
        // остаётся размытый ореол чужого цвета.
        .clipShape(Capsule(style: .continuous))
    }

    /// Тёплый ореол, разгорается от голоса.
    private func glow(_ capsule: CGSize, level: Double, transcribing: Bool) -> some View {
        Capsule(style: .continuous)
            .fill(transcribing ? DS.Tone.transcribing : DS.glow)
            .frame(width: capsule.width * 0.94, height: capsule.height * 0.86)
            .blur(radius: 24)
            .opacity(0.28 + 0.38 * level)
    }
}

/// Та же капелька без шейдеров. Лежит под настоящей и видна, только если та не
/// нарисовалась: пустого места на записи быть не должно. Слой отдельный, потому
/// что выключенный эффект гасит и то, на чём стоит.
struct PlainDrop: View {
    let size: CGSize
    let level: Double
    /// На распознавании вместо полоски голоса дышит точка, −1…1.
    let pulse: Double?

    var body: some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(LinearGradient(colors: DS.Aurora.cosmic, startPoint: .topLeading, endPoint: .bottomTrailing))
            if let pulse {
                Circle()
                    .fill(DS.Aurora.dotHighlight)
                    .frame(width: size.height * (0.24 + 0.1 * pulse))
            } else {
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [.clear, DS.accent, DS.Aurora.waveHighlight, DS.accent, .clear],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: size.width * 0.86, height: 2 + size.height * 0.4 * level)
            }
        }
        // Край прячется под стеклянной кромкой.
        .frame(width: size.width - 2, height: size.height - 2)
    }
}
