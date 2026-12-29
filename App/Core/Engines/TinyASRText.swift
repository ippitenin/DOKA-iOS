import Accelerate
import Foundation

/// Чистая логика вокруг tinyasr, без самой библиотеки: ответ → текст, выбор
/// языка, подъём громкости. Пороги сняты замером 29.12.2026 на живых записях.
enum TinyASRText {
    private struct Word: Decodable {
        let text: String
        /// Слово пишется слитно с предыдущим.
        let join: Bool?
        let start: Double?
        let end: Double?
    }

    /// Пауза длиннее этой начинает новый фрагмент при любой детализации.
    static let longPause: Double = 3

    /// Кусок ответа библиотеки (JSON-массив слов) в строку.
    static func text(fromPiece json: String) -> String {
        guard let words = try? JSONDecoder().decode([Word].self, from: Data(json.utf8)) else { return "" }
        return words.reduce(into: "") { result, word in
            if !result.isEmpty, word.join != true { result += " " }
            result += word.text
        }
    }

    /// Добавляет слова куска с временем. Время в файле только растёт, поэтому
    /// сбившуюся метку подтягиваем к предыдущему слову.
    static func append(piece json: String, to words: inout [TranscriptWord]) {
        guard let piece = try? JSONDecoder().decode([Word].self, from: Data(json.utf8)) else { return }
        for word in piece {
            let text = word.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let start = max(word.start ?? 0, words.last?.start ?? 0)
            let end = max(word.end ?? start, start)
            if word.join == true, let previous = words.last {
                words[words.count - 1] = TranscriptWord(text: previous.text + text, start: previous.start,
                                                        end: max(previous.end, end))
            } else {
                words.append(TranscriptWord(text: text, start: start, end: end))
            }
        }
    }

    /// Слова в результат той же формы, что приходит с сервера. Сегменты режем
    /// только по долгим паузам, на фрагменты их делит `TimestampDetail`.
    static func transcript(_ speech: FileSpeech, duration: Double) -> TranscriptResult {
        var groups: [[TranscriptWord]] = []
        for word in speech.words {
            if let last = groups.last?.last, word.start - last.end <= longPause {
                groups[groups.count - 1].append(word)
            } else {
                groups.append([word])
            }
        }
        let segments = groups.map { group in
            TranscriptSegment(speaker: nil, start: group[0].start, end: group[group.count - 1].end,
                              text: TranscriptSegmentSplitter.joinWords(group))
        }
        // Абзацы по полминуты: сплошную простыню на час читать нельзя.
        let paragraphs = TranscriptSegmentSplitter.split(segments: segments, words: speech.words)
        return TranscriptResult(fullText: paragraphs.map(\.text).joined(separator: "\n\n"), language: speech.language,
                                duration: duration, segments: paragraphs, rawSegments: segments,
                                words: speech.words, llmOutput: nil)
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
        var meter = Meter()
        meter.add(samples)
        return meter.level
    }

    /// Тот же замер порциями, для записи, которая целиком в память не нужна.
    /// Размер порции кратен окну, иначе хвосты порций выпадут из замера.
    struct Meter {
        private var levels: [Float] = []

        mutating func add(_ samples: [Float]) {
            levels += stride(from: 0, through: samples.count - window, by: window).map { start -> Float in
                var meanSquare: Float = 0
                samples.withUnsafeBufferPointer {
                    vDSP_measqv($0.baseAddress! + start, 1, &meanSquare, vDSP_Length(window))
                }
                return 10 * log10(max(meanSquare, 1e-12))
            }
        }

        var level: Float {
            guard !levels.isEmpty else { return -.infinity }
            let sorted = levels.sorted()
            return sorted[min(sorted.count - 1, sorted.count * 95 / 100)]
        }
    }

    /// Во сколько раз поднять громкость. `nil`, если трогать запись не надо.
    static func gain(for level: Float) -> Float? {
        guard level > silenceLevel, level < quietLevel else { return nil }
        return pow(10, min(targetLevel - level, maxGain) / 20)
    }

    static func amplify(_ samples: [Float], by gain: Float?) -> [Float] {
        guard let gain else { return samples }
        return vDSP.clip(vDSP.multiply(gain, samples), to: -1...1)
    }

    static func apply(to samples: [Float]) -> [Float] {
        amplify(samples, by: gain(for: level(of: samples)))
    }
}
