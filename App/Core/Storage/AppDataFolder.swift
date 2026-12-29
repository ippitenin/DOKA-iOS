import Foundation

/// Единственный источник правды о папке данных.
///
/// В macOS-версии половина этого файла — перенос папки в произвольное место
/// с откатом и проверкой путей. В песочнице iOS такого выбора нет вовсе,
/// поэтому осталась только адресация.
enum AppDataFolder {
    /// Application Support/DOKA — истории, статистика, журнал транскрибаций.
    static var currentURL: URL {
        #if DEBUG
        if Demo.data != nil { return Demo.folder }
        #endif
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = base.appendingPathComponent("DOKA", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }

    /// Локальные модели распознавания: перекачиваемый кеш, живёт отдельно.
    static var modelsURL: URL {
        let folder = currentURL.appendingPathComponent("Models", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }
}
