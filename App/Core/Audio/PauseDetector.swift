import Foundation

/// Замолчал ли человек. Ждёт начала речи, потом тишины подряд, и на этом
/// диктовка по команде заканчивается сама.
///
/// Тишина у всех разная: в комнате −60 дБ, на улице −40, а шёпот тише уличного
/// шума. Поэтому речь отличаем от фона последних секунд, он слышен между
/// словами. Пороги подобраны на записях стенда tinyasr, вслух и шёпотом.
struct PauseDetector {
    /// Столько тишины после речи считаем концом.
    static let pause: TimeInterval = 3
    /// Столько ждём первого слова: кнопку могли нажать случайно. Запись всё
    /// равно распознаётся, совсем тихий шёпот детектор может не расслышать.
    static let patience: TimeInterval = 15

    /// Судим кусками: один буфер в 20 мс слишком короткий.
    private static let blockLength: TimeInterval = 0.1
    /// Насколько речь громче фона, дБ. С запасом побольше терялся шёпот.
    private static let margin: Float = 5
    /// Щелчок короче стольких кусков паузу не прерывает. С тремя терялись
    /// короткие слова, и живая речь обрывалась чаще.
    private static let shortestWord = 2
    /// Фон помним столько кусков.
    private static let memory = 100
    /// Тише этого микрофон телефона не слышит, это цифровой ноль.
    private static let deafness: Float = -75

    private var energy: Float = 0
    private var filled: TimeInterval = 0
    /// Громкость последних кусков. Первые пять это обычная комната: иначе
    /// за фон сошла бы речь, начатая сразу.
    private var recent = [Float](repeating: -55, count: 5)
    private var next = 0
    /// Сколько громких кусков подряд.
    private var loud = 0
    private var quiet: TimeInterval = 0
    private var hasSpoken = false

    /// Очередной буфер. true: пора заканчивать запись.
    mutating func add(decibels: Float, duration: TimeInterval) -> Bool {
        energy += pow(10, max(decibels, Self.deafness) / 10) * Float(duration)
        filled += duration
        if filled >= Self.blockLength { closeBlock() }
        return quiet >= (hasSpoken ? Self.pause : Self.patience)
    }

    private mutating func closeBlock() {
        let level = 10 * log10(energy / Float(filled))
        let length = filled
        energy = 0
        filled = 0
        if recent.count < Self.memory { recent.append(level) } else {
            recent[next] = level
            next = (next + 1) % Self.memory
        }
        let background = recent.sorted()[recent.count / 10]
        let isLoud = level > background + Self.margin
        loud = isLoud ? loud + 1 : 0
        if loud >= Self.shortestWord {
            hasSpoken = true
            quiet = 0
        } else {
            quiet += length
        }
    }
}
