import Foundation

/// Громкость голоса для волны в клавиатуре. Приложение пишет её десятки раз в
/// секунду, клавиатура читает на каждом кадре, поэтому это четыре байта общей
/// памяти: файл в App Group, отображённый в обоих процессах.
final class KeyboardLevel: @unchecked Sendable {
    private let memory: UnsafeMutableRawPointer
    private static let size = MemoryLayout<UInt32>.size

    init?(folder: URL) {
        let file = open(folder.appendingPathComponent("keyboard-level").path, O_RDWR | O_CREAT, 0o600)
        guard file >= 0 else { return nil }
        defer { close(file) }
        guard ftruncate(file, off_t(Self.size)) == 0,
              let memory = mmap(nil, Self.size, PROT_READ | PROT_WRITE, MAP_SHARED, file, 0), memory != MAP_FAILED
        else { return nil }
        self.memory = memory
    }

    deinit { munmap(memory, Self.size) }

    /// 0…1. Запись одного выровненного слова не рвётся посередине.
    var value: Float {
        get {
            let level = Float(bitPattern: memory.load(as: UInt32.self))
            return level.isFinite ? min(max(level, 0), 1) : 0
        }
        set { memory.storeBytes(of: newValue.bitPattern, as: UInt32.self) }
    }

    static let shared = KeyboardMailbox.sharedFolder.flatMap(KeyboardLevel.init)
}
