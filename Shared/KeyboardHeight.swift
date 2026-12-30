import Foundation

/// Высота клавиатуры DOKA, при которой она вровень с системной: переключение
/// глобусом не должно двигать экран.
///
/// Спросить высоту не у кого. Без ограничения iOS оставляет клавиатуре ту, что
/// была в прошлый раз, а своё место над ней и под ней добавляет сама, и на каждой
/// версии по-разному. Поэтому числа измерены: `KeyboardTests` на iPhone SE, 13
/// mini, 14, 16, 17, 11, Air, 16 Plus и 17 Pro Max, iOS 26.5 и 27.0, 30.12.2026.
/// Системная взята с полосой подсказок, как она стоит в новом iPhone. Включена ли
/// полоса, чужой клавиатуре не узнать.
enum KeyboardHeight {
    /// Меньше панель не помещается.
    static let least: CGFloat = 236
    private static let landscape: CGFloat = 248

    static func fitting(screen: CGSize, system: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion) -> CGFloat {
        guard screen.height > screen.width else { return landscape }
        let isOld = system < 27
        switch screen.width {
        case 414...: return isOld ? 253 : 255
        case 390...: return isOld ? 243 : 236
        // Узкие: mini и телефон с кнопкой «Домой».
        default: return screen.height < 700 ? 243 : isOld ? 252 : 245
        }
    }
}
