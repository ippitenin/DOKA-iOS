import ActivityKit
import Foundation

/// Диктовка в Dynamic Island и на экране блокировки. Папка `Live/` входит и в
/// приложение, и в виджеты: приложение меняет состояние, виджет его рисует.
struct DictationActivity: ActivityAttributes {
    enum Phase: Codable, Hashable {
        /// Дежурим для клавиатуры до этого времени.
        case standby(until: Date)
        case recording(since: Date)
        case transcribing
        /// `copied`: текст лежит в буфере обмена, его осталось вставить.
        case done(text: String, copied: Bool)
        case failed(message: String)
    }

    typealias ContentState = Phase
}

extension DictationActivity.Phase {
    /// Система отводит на всё состояние 4 КБ, а на экран помещается пара строк.
    static let textLimit = 160

    static func done(_ text: String, copied: Bool) -> Self {
        .done(text: text.count > textLimit ? text.prefix(textLimit) + "…" : text, copied: copied)
    }

    /// После этого времени показанное уже неправда: iOS закрыла приложение, и
    /// обновить остров некому.
    func staleDate(now: Date = Date()) -> Date {
        switch self {
        case .standby(let until): return until
        case .recording(let since): return max(since, now).addingTimeInterval(3600)
        case .transcribing: return now.addingTimeInterval(180)
        case .done, .failed: return now.addingTimeInterval(60)
        }
    }
}
