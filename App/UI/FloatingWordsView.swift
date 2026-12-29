import SwiftUI
import UIKit

/// Слова на разных языках медленно всплывают по бокам главного экрана, как в
/// Mac-версии. Не переводятся намеренно: многоязычность и есть смысл.
///
/// Движением занимается Core Animation в системном процессе, поэтому в покое
/// приложение процессор не тратит. На Mac то же самое сделано кадрами SwiftUI.
struct FloatingWordsView: UIViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> WordsView { WordsView() }

    func updateUIView(_ view: WordsView, context: Context) {
        view.isHidden = reduceMotion
    }

    final class WordsView: UIView {
        private static let words = [
            "Привет", "Hello", "Hola", "Bonjour", "Ciao", "Hallo", "Olá", "你好", "こんにちは",
            "안녕", "Merhaba", "Hej", "Голос", "Voice", "Texte", "Слова", "Speak", "Текст"
        ]
        /// Одинаковый круг и равные сдвиги держат слова на расстоянии друг от друга.
        private static let cycle: CFTimeInterval = 26
        private let labels: [UILabel]

        init() {
            labels = Self.words.indices.map { index in
                let label = UILabel()
                label.text = Self.words[index]
                let size = 13 + Self.random(index, 5.1) * 8
                let base = UIFont.systemFont(ofSize: size, weight: .medium)
                label.font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
                label.textColor = .label
                label.sizeToFit()
                label.layer.opacity = 0
                return label
            }
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
            clipsToBounds = true
            labels.forEach(addSubview)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        private var animatedSize = CGSize.zero

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != animatedSize, bounds.width > 0 else { return }
            animatedSize = bounds.size
            for (index, label) in labels.enumerated() { animate(label, index: index) }
        }

        private func animate(_ label: UILabel, index: Int) {
            let left = index.isMultiple(of: 2)
            let band = 0.05 + Self.random(index, 1.3) * 0.13
            let half = label.bounds.width / 2
            let x = left ? max(band * bounds.width, half + 6) : min((1 - band) * bounds.width, bounds.width - half - 6)
            let sway = 5 + Self.random(index, 2.2) * 4

            let path = CAKeyframeAnimation(keyPath: "position")
            path.values = (0...8).map { step -> CGPoint in
                let t = Double(step) / 8
                return CGPoint(x: x + sin(t * 2 * .pi + Double(index)) * sway, y: (1.06 - t * 1.12) * bounds.height)
            }
            path.calculationMode = .cubic

            let peak = 0.05 + Self.random(index, 7.3) * 0.08
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = (0...8).map { peak * sin(.pi * Double($0) / 8) }

            let group = CAAnimationGroup()
            group.animations = [path, fade]
            group.duration = Self.cycle
            group.repeatCount = .infinity
            // Иначе после возвращения из фона слова исчезли бы.
            group.isRemovedOnCompletion = false
            let perColumn = Double(Self.words.count / 2)
            group.timeOffset = (Double(index / 2) + (left ? 0 : 0.5)) / perColumn * Self.cycle
            label.layer.add(group, forKey: "float")
        }

        /// Один и тот же рисунок на каждом показе.
        private static func random(_ index: Int, _ salt: Double) -> Double {
            let value = sin(Double(index) * 127.1 + salt * 311.7) * 43758.5453
            return value - floor(value)
        }
    }
}
