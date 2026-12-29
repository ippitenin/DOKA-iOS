import Foundation

/// Движок распознавания. Реализации живут за одним интерфейсом,
/// поэтому ветвление «какой движок» существует ровно в одном месте —
/// в фабрике, а не расползается по контроллерам.
/// Порядок кейсов — порядок в настройках и очередь запасных движков.
enum SpeechEngineID: String, CaseIterable, Identifiable {
    case tinyASR       // модель внутри приложения, работает сразу и в фоне
    case nexara        // сетевой сервис
    case appleSpeech   // системный on-device, iOS 26+
    case whisperKit    // локальная модель Whisper

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tinyASR: return L("engine.tinyasr")
        case .nexara: return L("engine.nexara")
        case .appleSpeech: return L("engine.apple")
        case .whisperKit: return L("engine.whisper")
        }
    }

    /// Где считает и какие языки знает.
    var about: String {
        switch self {
        case .tinyASR: return L("engine.tinyasr.about")
        case .nexara: return L("engine.nexara.about")
        case .appleSpeech: return L("engine.apple.about")
        case .whisperKit: return L("engine.whisper.about")
        }
    }
}

/// Готовность движка к работе — единственный источник правды для UI:
/// кнопка записи гейтится им, и других редакций этой проверки быть не должно.
enum EngineReadiness: Equatable {
    case ready
    case needsAPIKey                  // сетевой сервис без ключа
    case needsDownload                // модель или языковой ассет не скачаны
    case downloading(Double)
    case preparing                    // компиляция модели под чип
    case unsupported(String)          // например, Apple-движок на iOS < 26
    case failed(String)

    var isReady: Bool { self == .ready }
}

/// Результат диктовки: текст плюс метаданные для истории.
struct DictationOutput {
    let text: String
    let detectedLanguage: String?
    let modelTag: String
    let providerTag: String
}

enum EngineError: LocalizedError {
    case notReady(EngineReadiness)
    case emptyResult
    case underlying(Error)

    var errorDescription: String? {
        switch self {
        case .notReady(.needsAPIKey): return L("error.noAPIKey")
        case .notReady(.needsDownload): return L("error.modelNotDownloaded")
        case .notReady(.preparing): return L("common.preparing")
        case .notReady(.downloading): return L("common.downloading")
        case .notReady(.unsupported(let why)): return why
        case .notReady: return L("error.engineNotReady")
        case .emptyResult: return L("error.emptyText")
        case .underlying(let error): return error.localizedDescription
        }
    }
}

@MainActor
protocol SpeechEngine: AnyObject {
    var id: SpeechEngineID { get }
    var readiness: EngineReadiness { get }
    /// Резать ли тишину перед распознаванием. Движку со своим детектором речи
    /// нужна запись целиком.
    var wantsSilenceRemoval: Bool { get }

    /// Идемпотентная дорогая подготовка: скачать ассеты, загрузить и прогреть модель.
    func prepare() async throws

    /// Диктовка: WAV 16 кГц mono на входе, чистый текст на выходе.
    func transcribe(wavURL: URL, language: String?) async throws -> DictationOutput

    /// Освободить память: уход в фон, предупреждение о памяти, простой.
    func release()
}

extension SpeechEngine {
    var wantsSilenceRemoval: Bool { true }
}

/// Выбор реализации по идентификатору. Единственная точка ветвления.
@MainActor
enum SpeechEngineFactory {
    private static var cache: [SpeechEngineID: any SpeechEngine] = [:]

    static func engine(for id: SpeechEngineID) -> any SpeechEngine {
        if let existing = cache[id] { return existing }
        let engine: any SpeechEngine
        switch id {
        case .tinyASR:
            engine = TinyASREngine()
        case .nexara:
            engine = NexaraEngine()
        case .appleSpeech:
            if #available(iOS 26.0, *) {
                engine = AppleSpeechEngine()
            } else {
                engine = UnavailableEngine(id: .appleSpeech, reason: L("error.needsIOS26"))
            }
        case .whisperKit:
            engine = WhisperKitEngine()
        }
        cache[id] = engine
        return engine
    }

    static func releaseAll() {
        cache.values.forEach { $0.release() }
    }
}

/// Заглушка для движка, недоступного на этом устройстве или ещё не сделанного.
@MainActor
final class UnavailableEngine: SpeechEngine {
    let id: SpeechEngineID
    private let reason: String

    init(id: SpeechEngineID, reason: String) {
        self.id = id
        self.reason = reason
    }

    var readiness: EngineReadiness { .unsupported(reason) }
    func prepare() async throws { throw EngineError.notReady(readiness) }
    func transcribe(wavURL: URL, language: String?) async throws -> DictationOutput {
        throw EngineError.notReady(readiness)
    }
    func release() {}
}
