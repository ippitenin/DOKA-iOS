import Accelerate
import Foundation

/// Чистая логика вокруг tinyasr, без самой библиотеки: ответ → текст, выбор
/// языка, подъём громкости. Пороги сняты замером 29.12.2026 на живых записях.
enum TinyASRText {
    private struct Word: Decodable {
        let text: String
        /// Слово пишется слитно с предыдущим.
        let join: Bool?
    }

    /// Кусок ответа библиотеки (JSON-массив слов) в строку.
    static func text(fromPiece json: String) -> String {
        guard let words = try? JSONDecoder().decode([Word].self, from: Data(json.utf8)) else { return "" }
        return words.reduce(into: "") { result, word in
            if !result.isEmpty, word.join != true { result += " " }
            result += word.text
        }
    }
}

enum TinyASRLanguage {
    enum Choice: Equatable {
        case fixed(String)
        /// «Авто»: язык выбирает определитель, решение принимает `resolve`.
        case detect
        case unsupported
    }

    /// Языки вшитой модели, они же кандидаты определителя.
    static let supported = ["ru", "en", "uk"]
    static let fallback = "ru"

    /// Ниже этих уверенностей определителю не верим. Русские фразы в пару слов
    /// он принимал за украинские с уверенностью до 0,91 и за английские до 0,14.
    /// Русский режим английские вставки и так пишет латиницей.
    private static let minProbability: [String: Float] = ["en": 0.3, "uk": 0.95]

    static func choice(for language: String?) -> Choice {
        guard let language, language != "auto" else { return .detect }
        return supported.contains(language) ? .fixed(language) : .unsupported
    }

    /// `detected == nil` — речи в записи не нашлось.
    static func resolve(detected: String?, probability: Float) -> String {
        guard let detected, supported.contains(detected),
              probability >= minProbability[detected, default: 0] else { return fallback }
        return detected
    }
}

/// Подъём громкости тихой записи. Детектор речи внутри tinyasr не слышит
/// шёпот и выбрасывает его: на 80 фразах шёпотом терялась почти половина слов,
/// с подъёмом потери втрое меньше. Обычную речь не трогаем.
enum TinyASRGain {
    /// Запись громче этого — обычная речь (дБ).
    static let quietLevel: Float = -37
    /// Тише этого речи нет, поднимать нечего.
    static let silenceLevel: Float = -70
    static let targetLevel: Float = -20
    static let maxGain: Float = 30
    /// Окно измерения: 20 мс при 16 кГц.
    private static let window = 320

    /// Уровень речи: 95-й процентиль громкости коротких окон. Среднее по
    /// записи занижали бы паузы.
    static func level(of samples: [Float]) -> Float {
        var levels = stride(from: 0, through: samples.count - window, by: window).map { start -> Float in
            var meanSquare: Float = 0
            samples.withUnsafeBufferPointer {
                vDSP_measqv($0.baseAddress! + start, 1, &meanSquare, vDSP_Length(window))
            }
            return 10 * log10(max(meanSquare, 1e-12))
        }
        guard !levels.isEmpty else { return -.infinity }
        levels.sort()
        return levels[min(levels.count - 1, levels.count * 95 / 100)]
    }

    static func apply(to samples: [Float]) -> [Float] {
        let level = level(of: samples)
        guard level > silenceLevel, level < quietLevel else { return samples }
        let gain = pow(10, min(targetLevel - level, maxGain) / 20)
        return vDSP.clip(vDSP.multiply(gain, samples), to: -1...1)
    }
}
