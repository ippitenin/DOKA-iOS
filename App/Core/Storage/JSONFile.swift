import Foundation

/// Журнал на диске, который нельзя потерять. Нечитаемый откладывается рядом под
/// именем `….broken.json`: иначе первая же запись стёрла бы его.
struct JSONFile {
    let url: URL

    private var broken: URL { url.deletingPathExtension().appendingPathExtension("broken.json") }
    /// Журнал когда-то не прочитался и ждёт рядом. Пока он там, файлы, о которых
    /// знал только он, удалять рано.
    var hasBrokenCopy: Bool { FileManager.default.fileExists(atPath: broken.path) }

    func read<Value: Decodable>(_ type: Value.Type = Value.self) -> Value? {
        if let value = decode(type) { return value }
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        forgetBrokenCopy()
        try? FileManager.default.moveItem(at: url, to: broken)
        return nil
    }

    /// То же, но нечитаемый файл остаётся на месте: его удалят вместе с записью.
    func decode<Value: Decodable>(_ type: Value.Type) -> Value? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    /// Человек стёр всё, и отложенное тоже.
    func forgetBrokenCopy() { try? FileManager.default.removeItem(at: broken) }

    @discardableResult
    func write(_ value: some Encodable) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}
