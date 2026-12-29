import Foundation
import WhisperKit

/// Скачивание и хранение локальной модели Whisper.
///
/// Урезанная версия macOS-хранилища: там же живут Parakeet и диаризатор,
/// на телефоне модель одна. Модели лежат в Application Support/DOKA/Models —
/// это перекачиваемый кеш, в резервные копии ему не надо.
@MainActor
final class WhisperModelStore: ObservableObject {
    static let shared = WhisperModelStore()

    enum State: Equatable {
        case notDownloaded
        case downloading(Double)
        case preparing
        case ready
        case failed(String)
    }

    @Published private(set) var state: State = .notDownloaded
    private var downloadTask: Task<Void, Never>?

    private init() {
        state = Self.modelExists ? .ready : .notDownloaded
    }

    // MARK: - Пути

    /// База скачивания: HubApi раскладывает внутрь по схеме
    /// `models/<владелец>/<репозиторий>/<вариант>`.
    nonisolated static var base: URL {
        AppDataFolder.modelsURL.appendingPathComponent("whisper", isDirectory: true)
    }

    nonisolated static var modelFolder: URL {
        base.appendingPathComponent("models/argmaxinc/whisperkit-coreml", isDirectory: true)
            .appendingPathComponent(variant, isDirectory: true)
    }

    /// Вариант модели. На телефоне large-v3-turbo — это 1.6 ГБ загрузки и
    /// пиковые полтора-два гигабайта оперативки на инференсе, что для младших
    /// устройств смертельно. Поэтому крупный вариант только там, где памяти
    /// хватает с запасом; в симуляторе всегда маленький — он для проверки логики.
    nonisolated static var variant: String {
        #if targetEnvironment(simulator)
        return "openai_whisper-small"
        #else
        return ProcessInfo.processInfo.physicalMemory >= 6_000_000_000
            ? "openai_whisper-large-v3-v20240930"
            : "openai_whisper-small"
        #endif
    }

    nonisolated static var modelExists: Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: modelFolder.appendingPathComponent("AudioEncoder.mlmodelc").path)
            && fm.fileExists(atPath: modelFolder.appendingPathComponent("TextDecoder.mlmodelc").path)
    }

    var approxDownloadBytes: Int64 {
        Self.variant.contains("large") ? 1_600_000_000 : 500_000_000
    }

    // MARK: - Скачивание

    /// Возвращается, когда загрузка кончилась, чем бы она ни кончилась.
    func download() async {
        if let downloadTask { return await downloadTask.value }
        state = .downloading(0)
        let task = Task { [weak self] in
            do {
                _ = try await WhisperKit.download(
                    variant: Self.variant,
                    downloadBase: Self.base,
                    progressCallback: { progress in
                        Task { @MainActor [weak self] in
                            // Квантуем до процента: колбэк приходит на каждый
                            // чанк, иначе SwiftUI перерисовывается сотни раз в секунду.
                            let value = (progress.fractionCompleted * 100).rounded() / 100
                            if case .downloading(let current) = self?.state, current == value { return }
                            self?.state = .downloading(value)
                        }
                    }
                )
                try Task.checkCancellation()
                await MainActor.run { self?.state = Self.modelExists ? .ready : .failed(L("error.modelNotDownloaded")) }
            } catch {
                if error is CancellationError || Task.isCancelled {
                    self?.removePartial()
                    await MainActor.run { self?.state = .notDownloaded }
                } else {
                    systemLog("скачивание модели не удалось: \(error.localizedDescription)")
                    self?.removePartial()
                    await MainActor.run { self?.state = .failed(error.localizedDescription) }
                }
            }
            await MainActor.run { self?.downloadTask = nil }
        }
        downloadTask = task
        await task.value
    }

    func cancelDownload() {
        downloadTask?.cancel()
        downloadTask = nil
    }

    func remove() {
        cancelDownload()
        removePartial()
        state = .notDownloaded
    }

    /// Огрызок недокачанной модели притворился бы готовой — сносим целиком.
    private nonisolated func removePartial() {
        try? FileManager.default.removeItem(at: Self.base)
    }
}
