import SwiftUI

/// Дизайн-токены DOKA. Цвета и характер анимаций те же, что в Mac-версии
/// (`UI/DesignSystem/DesignTokens.swift`), радиусы и отступы свои, под iPhone.
/// Новый экран берёт числа и цвета только отсюда.
enum DS {
    /// Фирменный персиковый: выделение и главные кнопки.
    static let accent = Color(red: 0.99, green: 0.57, blue: 0.40)
    /// Тот же коралл для текста и значков. На светлом фоне он темнее, иначе
    /// подписи не читаются.
    static let accentText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.99, green: 0.57, blue: 0.40, alpha: 1)
            : UIColor(red: 0.85, green: 0.34, blue: 0.17, alpha: 1)
    })
    /// Свечения фона.
    static let glow = Color(red: 1.0, green: 0.60, blue: 0.42)
    /// Глубокий коралл, низ градиента главных кнопок.
    static let coral = Color(red: 1.0, green: 0.46, blue: 0.33)

    enum Radius {
        /// Карточка. В iOS 26 углы крупнее, чем на Mac.
        static let card: CGFloat = 24
        static let tile: CGFloat = 16
        static let field: CGFloat = 14
        /// Клавиши клавиатуры, в тон системным.
        static let key: CGFloat = 9
    }

    /// Шкала отступов. Чисел мимо неё в вёрстке нет.
    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32

        /// Поля экрана: на одной линии с большим заголовком и строками списков.
        static let screen: CGFloat = l
        static let cardPadding: CGFloat = l
        /// Между карточками.
        static let stack: CGFloat = m
    }

    /// Палец, меньше нельзя.
    static let touch: CGFloat = 44

    enum Anim {
        static let section: Animation = .smooth(duration: 0.3)
        static let control: Animation = .snappy(duration: 0.2)
        /// Кнопка записи раскрывается в капельку.
        static let record: Animation = .spring(duration: 0.45, bounce: 0.22)
    }

    /// Непрозрачная основа фона: на Mac её роль играет размытый рабочий стол.
    static func backdrop(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.115, green: 0.115, blue: 0.185) : Color(red: 0.955, green: 0.960, blue: 0.985)
    }

    /// Палитра mesh-фона, сетка 3×3 слева направо и сверху вниз.
    static func meshColors(for scheme: ColorScheme) -> [Color] {
        switch scheme {
        case .dark:
            return [
                Color(red: 0.135, green: 0.135, blue: 0.225),
                Color(red: 0.155, green: 0.150, blue: 0.265),
                Color(red: 0.125, green: 0.145, blue: 0.235),
                Color(red: 0.150, green: 0.145, blue: 0.260),
                Color(red: 0.200, green: 0.180, blue: 0.345),
                Color(red: 0.140, green: 0.150, blue: 0.280),
                Color(red: 0.125, green: 0.145, blue: 0.250),
                Color(red: 0.180, green: 0.160, blue: 0.300),
                Color(red: 0.160, green: 0.145, blue: 0.265)
            ]
        default:
            return [
                Color(red: 0.93, green: 0.95, blue: 0.99),
                Color(red: 0.90, green: 0.92, blue: 0.99),
                Color(red: 0.94, green: 0.96, blue: 1.00),
                Color(red: 0.91, green: 0.94, blue: 0.99),
                Color(red: 0.87, green: 0.90, blue: 0.98),
                Color(red: 0.92, green: 0.95, blue: 1.00),
                Color(red: 0.94, green: 0.97, blue: 1.00),
                Color(red: 0.90, green: 0.93, blue: 0.99),
                Color(red: 0.93, green: 0.96, blue: 1.00)
            ]
        }
    }

    /// Лепестки логотипа одним градиентом.
    enum Logo {
        static let markLight = Color(red: 0.98, green: 0.78, blue: 0.66)
        static let markDeep = Color(red: 0.99, green: 0.55, blue: 0.38)
    }

    /// Капелька записи «Аврора».
    enum Aurora {
        static let indigo = Color(red: 0.55, green: 0.56, blue: 0.99)
        static let waveHighlight = Color(red: 1.0, green: 0.93, blue: 0.88)
        static let dotHighlight = Color(red: 0.72, green: 0.79, blue: 1.0)
        static let cosmic: [Color] = [
            Color(red: 0.07, green: 0.06, blue: 0.18),
            Color(red: 0.13, green: 0.09, blue: 0.25),
            Color(red: 0.10, green: 0.07, blue: 0.20)
        ]
    }

    /// Тёплая подсветка нижнего края экрана во время записи.
    enum ScreenGlow {
        static let peach = Color(red: 1.00, green: 0.58, blue: 0.38)
        static let amber = Color(red: 1.00, green: 0.70, blue: 0.44)
        static let coral = Color(red: 1.00, green: 0.42, blue: 0.34)
    }

    /// Состояния: запись, распознавание, ошибка, готово.
    enum Tone {
        static let recording = DS.accent
        static let transcribing = Color(red: 0.55, green: 0.62, blue: 0.99)
        static let warning = Color(red: 1.0, green: 0.70, blue: 0.28)
        static let danger = Color(red: 1.0, green: 0.36, blue: 0.36)
        /// Он же для текста, на светлом фоне темнее.
        static let dangerText = Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 1.0, green: 0.45, blue: 0.43, alpha: 1)
                : UIColor(red: 0.80, green: 0.14, blue: 0.16, alpha: 1)
        })
        static let ready = Color(red: 0.36, green: 0.80, blue: 0.56)
        /// Он же для текста, на светлом фоне темнее.
        static let readyText = Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.36, green: 0.80, blue: 0.56, alpha: 1)
                : UIColor(red: 0.09, green: 0.49, blue: 0.29, alpha: 1)
        })
    }

    /// Плитки разделов, приглушённые, как в сайдбаре Mac-версии.
    enum Tile {
        static let dashboard = Color(red: 0.36, green: 0.52, blue: 0.84)
        static let general = Color(red: 0.52, green: 0.54, blue: 0.58)
        static let sound = Color(red: 0.72, green: 0.42, blue: 0.58)
        static let keyboard = Color(red: 0.56, green: 0.47, blue: 0.76)
        static let dictionary = Color(red: 0.78, green: 0.57, blue: 0.38)
        static let service = Color(red: 0.44, green: 0.63, blue: 0.50)
        static let history = Color(red: 0.40, green: 0.61, blue: 0.66)
        static let files = Color(red: 0.62, green: 0.45, blue: 0.66)
        static let library = Color(red: 0.76, green: 0.47, blue: 0.40)
    }
}
