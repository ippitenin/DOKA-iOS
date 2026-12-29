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
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let value = try? JSONDecoder().decode(type, from: data) { return value }
        try? FileManager.default.removeItem(at: broken)
        try? FileManager.default.moveItem(at: url, to: broken)
        return nil
    }

    @discardableResult
    func write(_ value: some Encodable) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}
