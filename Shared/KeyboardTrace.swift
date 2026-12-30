import Foundation

/// Журнал клавиатуры: `Library/Caches/keyboard-trace.txt` в общей папке, другие
/// папки `devicectl` наружу не отдаёт. На телефоне о своей высоте и памяти она
/// рассказывает только так. Набранного и надиктованного здесь нет.
/// В выпускной сборке всё это пустышки.
enum KeyboardTrace {
    #if DEBUG
    private static let queue = DispatchQueue(label: "com.pitenin.doka.trace")
    private static let url = KeyboardMailbox.sharedFolder?.appendingPathComponent("Library/Caches/keyboard-trace.txt")

    static func write(_ line: @autoclosure () -> String) {
        guard let url else { return }
        let text = "\(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) [\(getpid())] \(line()), память \(memory) МБ\n"
        queue.async {
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(text.utf8))
            } else {
                try? Data(text.utf8).write(to: url)
            }
        }
    }

    /// Та самая память, по которой iOS закрывает расширения.
    private static var memory: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? Int(info.phys_footprint) / 1_048_576 : -1
    }
    #else
    static func write(_ line: @autoclosure () -> String) {}
    #endif
}
