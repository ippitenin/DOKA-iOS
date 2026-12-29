import Foundation

/// Сколько хранить звук диктовок. Тексты остаются всегда.
/// Перенесён из DOKA-macOS (`Storage/Retention.swift`).
enum AudioRetention: String, CaseIterable, Identifiable {
    case day1, day3, day7, day14, day30, forever

    var id: String { rawValue }

    var title: String { L("audioRetention.\(rawValue)") }

    /// nil: хранить всегда.
    var days: Int? {
        switch self {
        case .day1: return 1
        case .day3: return 3
        case .day7: return 7
        case .day14: return 14
        case .day30: return 30
        case .forever: return nil
        }
    }
}
