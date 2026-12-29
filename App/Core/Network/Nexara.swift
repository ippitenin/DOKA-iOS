import Foundation

/// Облачный сервис распознавания, единственный, куда DOKA ходит по сети. Без
/// ключа не работает, а запись уходит туда, только если его выбрал человек.
enum Nexara {
    static let endpoint = URL(string: "https://api.nexara.ru/api/v1/audio/transcriptions")!
    static let model = "whisper-1"
    /// Имя записи в Связке ключей, менять нельзя: сохранённый ключ потерялся бы.
    private static let account = "nexara-api-key"

    static var apiKey: String? { KeychainHelper.get(account) }

    @discardableResult
    static func saveAPIKey(_ key: String) -> Bool { KeychainHelper.set(key, for: account) }
}

enum NexaraError: LocalizedError {
    case invalidKey          // 401
    case noFunds             // 402
    case rateLimited         // 429
    case server(Int)
    case badResponse         // 2xx, но тело не разобрать
    case network(Error)
    case emptyText
    case readFailed          // файл не прочитать с диска
    case jobNotFound         // задача не найдена, или прошло 12 часов
    case jobFailed(String)   // сервер не справился с задачей

    /// Ошибка по коду ответа. nil: всё в порядке.
    init?(status: Int) {
        switch status {
        case 200..<300: return nil
        case 401: self = .invalidKey
        case 402: self = .noFunds
        case 429: self = .rateLimited
        default: self = .server(status)
        }
    }

    /// Может пройти само: ждать и спрашивать дальше.
    var isTemporary: Bool {
        switch self {
        case .network, .rateLimited, .server: return true
        default: return false
        }
    }

    var errorDescription: String? {
        switch self {
        case .invalidKey: return L("error.invalidKey")
        case .noFunds: return L("error.noFunds")
        case .rateLimited: return L("error.rateLimited")
        case .server(let code): return L("error.server", code)
        case .badResponse: return L("error.badResponse")
        case .network: return L("error.network")
        case .emptyText: return L("error.emptyText")
        case .readFailed: return L("transcribe.error.readFailed")
        case .jobNotFound: return L("transcribe.async.jobNotFound")
        case .jobFailed(let message): return L("transcribe.async.jobFailed", message)
        }
    }
}
