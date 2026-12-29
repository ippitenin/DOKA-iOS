import Foundation

/// Журнал работы в фоне: Documents/keyboard-log.txt. Нужен потому, что поведение
/// в фоне на телефоне и в симуляторе разное, а подключиться отладчиком нельзя:
/// под ним iOS приложение не усыпляет. Текст диктовок сюда не пишем.
/// В выпускной сборке всё это пустышки.
enum DebugLog {
    #if DEBUG
    static let url = URL.documentsDirectory.appendingPathComponent("keyboard-log.txt")
    private static let queue = DispatchQueue(label: "com.pitenin.doka.log")
    private static var heartbeat: DispatchSourceTimer?
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    static func write(_ line: String) {
        let date = Date()
        queue.async { append("\(formatter.string(from: date)) \(line)\n") }
    }

    /// Отметка раз в пять секунд: пропали отметки — процесс спал.
    static func startHeartbeat() {
        queue.async {
            guard heartbeat == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 5, repeating: 5)
            timer.setEventHandler { append("\(formatter.string(from: Date())) ·\n") }
            timer.resume()
            heartbeat = timer
        }
    }

    private static func append(_ text: String) {
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(text.utf8))
        } else {
            try? Data(text.utf8).write(to: url)
        }
    }
    #else
    static func write(_ line: @autoclosure () -> String) {}
    static func startHeartbeat() {}
    #endif
}
