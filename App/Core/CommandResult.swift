import Foundation

/// Текст последней диктовки для тех, кто ждёт её конца. «Диктовать» отдаёт его
/// Быстрой команде, а та копирует: самой DOKA из фона буфер обмена закрыт.
@MainActor
final class CommandResult {
    private var waiters: [UUID: CheckedContinuation<String?, Never>] = [:]

    /// Диктовка кончилась. nil: текста нет, отменили или не вышло.
    func finish(_ text: String?) {
        let ready = waiters.values
        waiters = [:]
        ready.forEach { $0.resume(returning: text) }
    }

    /// Ждёт конца диктовки, но не дольше `limit`: команде iOS даёт полминуты.
    /// Опоздавший текст не пропадёт, он в истории и у клавиатуры.
    func wait(limit: Duration?) async -> String? {
        let id = UUID()
        let timer = limit.map { limit in
            Task { [weak self] in
                try? await Task.sleep(for: limit)
                guard !Task.isCancelled else { return }
                self?.waiters.removeValue(forKey: id)?.resume(returning: nil)
            }
        }
        defer { timer?.cancel() }
        return await withCheckedContinuation { waiters[id] = $0 }
    }
}
