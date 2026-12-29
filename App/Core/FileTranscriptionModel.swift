import SwiftUI
import UIKit

/// Расшифровка одного файла: выбрали, распознали, положили в библиотеку.
/// Утилита сама по себе: историю и статистику диктовок не трогает, словарь
/// замен не применяет, в буфер обмена ничего не кладёт.
@MainActor
final class FileTranscriptionModel: ObservableObject {
    static let shared = FileTranscriptionModel()

    enum Place: CaseIterable {
        case onDevice, nexara
    }

    struct PickedFile: Equatable {
        let url: URL
        let name: String
        let size: Int64?
    }

    enum Phase: Equatable {
        case idle
        case picked
        /// Доля готового; `nil`, пока её не узнать.
        case running(Double?)
        case done(UUID)
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var file: PickedFile?
    /// Запись, которая считается прямо сейчас: в списке её нет, она в карточке.
    @Published private(set) var runningID: UUID?
    @Published var place: Place = .onDevice {
        didSet { if !languages.contains(where: { $0.id == language }) { language = "auto" } }
    }
    @Published var diarize = false
    @Published var language: String

    private let store = TranscriptHistoryStore.shared
    private var task: Task<Void, Never>?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    private init() {
        let preferred = SettingsStore.shared.language
        language = TinyASRLanguage.supported.contains(preferred) ? preferred : "auto"
        #if DEBUG
        if Demo.state == "file" { choose(Demo.file) }
        // Настоящий файл без выбора пальцем: проверка из скрипта.
        if let path = ProcessInfo.processInfo.environment["DOKA_FILE"] {
            choose(URL(fileURLWithPath: path))
            start()
        }
        #endif
    }

    var isRunning: Bool {
        if case .running = phase { return true }
        return false
    }

    var languages: [TranscriptionLanguage] {
        place == .nexara ? TranscriptionLanguage.all
            : TranscriptionLanguage.all.filter { $0.id == "auto" || TinyASRLanguage.supported.contains($0.id) }
    }

    // MARK: - Действия

    func choose(_ url: URL) {
        guard !isRunning else { return }
        let size = Self.reading(url) { try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize }
        file = PickedFile(url: url, name: url.lastPathComponent, size: size.map(Int64.init))
        #if DEBUG
        if Demo.isOn { file = PickedFile(url: url, name: url.lastPathComponent, size: 12_400_000) }
        #endif
        phase = .picked
    }

    func clear() {
        guard !isRunning else { return }
        file = nil
        phase = .idle
    }

    func start() {
        guard let file, !isRunning else { return }
        phase = .running(place == .onDevice ? 0 : nil)
        holdScreen(true)
        task = Task {
            do {
                let id = try await transcribe(file)
                guard !Task.isCancelled else { return }
                finish(.done(id), .success)
            } catch {
                // Отменённую уже убрал `cancel`, а сейчас может идти следующая.
                guard !Task.isCancelled else { return }
                dropPending()
                finish(.failed(error.localizedDescription), .error)
            }
        }
    }

    /// Файл остаётся выбранным: передумать и начать снова можно сразу.
    func cancel() {
        guard isRunning else { return }
        task?.cancel()
        dropPending()
        finish(.picked, .warning)
    }

    /// Открытую из карточки запись удалили: показывать «Открыть» больше нечего.
    func forget(_ id: UUID) {
        if phase == .done(id) { clear() }
    }

    private func finish(_ phase: Phase, _ event: Haptics.Event) {
        task = nil
        runningID = nil
        holdScreen(false)
        self.phase = phase
        Haptics.play(event)
    }

    private func dropPending() {
        if let runningID { store.delete(runningID) }
        runningID = nil
    }

    // MARK: - Распознавание

    private func transcribe(_ file: PickedFile) async throws -> UUID {
        #if DEBUG
        if Demo.isOn { return try await drawDemo(file) }
        #endif
        let scoped = file.url.startAccessingSecurityScopedResource()
        defer { if scoped { file.url.stopAccessingSecurityScopedResource() } }
        return place == .onDevice ? try await onDevice(file) : try await throughNexara(file)
    }

    private func onDevice(_ file: PickedFile) async throws -> UUID {
        guard let engine = SpeechEngineFactory.engine(for: .tinyASR) as? TinyASREngine else {
            throw EngineError.notReady(.failed(""))
        }
        let audio = try await AudioFileDecoder.decodeToWav(file.url)
        defer { try? FileManager.default.removeItem(at: audio.url) }
        try Task.checkCancellation()
        let id = begin(file, provider: FileTranscriptRecord.localProvider)
        // Копия для плеера готовится рядом с распознаванием и успевает раньше.
        async let archive = AudioStore.files.encode(wavURL: audio.url, recordID: id)
        do {
            let speech = try await engine.transcribeFile(wavURL: audio.url, language: requestLanguage) { [weak self] share in
                Task { @MainActor in self?.advance(share, id) }
            }
            await store.markDone(id, result: TinyASRText.transcript(speech, duration: audio.duration),
                                 audioFileName: await archive)
        } catch {
            Self.discard(await archive)
            throw error
        }
        return id
    }

    private func throughNexara(_ file: PickedFile) async throws -> UUID {
        // Keychain может задуматься, главный поток в это время свободен.
        let key = await Task.detached { KeychainHelper.getAPIKey(for: .builtin) }.value
        guard let key, let config = SettingsStore.shared.providerConfig else {
            throw EngineError.notReady(.needsAPIKey)
        }
        try Task.checkCancellation()
        let id = begin(file, provider: "nexara")
        async let archive = Self.archive(file.url, id: id)
        do {
            let client = FileTranscriptionClient()
            let options = FileTranscriptionOptions(language: requestLanguage, diarize: diarize)
            let job = try await client.submitAsync(fileURL: file.url, options: options, apiKey: key, config: config)
            try Task.checkCancellation()
            store.setJobID(id, jobID: job)
            let deadline = Date().addingTimeInterval(TranscriptHistoryStore.serverResultLifetime)
            let result = try await client.waitForResult(jobID: job, apiKey: key, config: config, detail: .server, deadline: deadline)
            await store.markDone(id, result: result, audioFileName: await archive)
        } catch {
            Self.discard(await archive)
            throw error
        }
        return id
    }

    /// Звук записи, которой не будет.
    private static func discard(_ audioFileName: String?) {
        if let audioFileName { AudioStore.files.removeFile(named: audioFileName) }
    }

    /// Контейнеры, которых iPhone не знает, сервер расшифрует, а слушать их негде.
    nonisolated private static func archive(_ url: URL, id: UUID) async -> String? {
        guard let audio = try? await AudioFileDecoder.decodeToWav(url) else { return nil }
        defer { try? FileManager.default.removeItem(at: audio.url) }
        return await AudioStore.files.encode(wavURL: audio.url, recordID: id)
    }

    private var requestLanguage: String? { language == "auto" ? nil : language }

    private func begin(_ file: PickedFile, provider: String) -> UUID {
        let id = store.addPending(fileName: file.name, provider: provider)
        runningID = id
        return id
    }

    private func advance(_ share: Double, _ id: UUID) {
        guard runningID == id, isRunning else { return }
        phase = .running(share)
    }

    private static func reading<T>(_ url: URL, _ body: () -> T) -> T {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return body()
    }

    /// Пока файл считается, экран не гаснет, а после сворачивания iOS даёт ещё
    /// около полуминуты. Дальше счёт замирает и продолжается при возвращении.
    private func holdScreen(_ isOn: Bool) {
        UIApplication.shared.isIdleTimerDisabled = isOn
        if isOn {
            backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in self?.endBackgroundTask() }
        } else {
            endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    #if DEBUG
    private func drawDemo(_ file: PickedFile) async throws -> UUID {
        let id = begin(file, provider: FileTranscriptRecord.localProvider)
        for step in 1...20 {
            try await Task.sleep(for: .milliseconds(100))
            advance(Double(step) / 20, id)
        }
        if Demo.fails { throw EngineError.emptyResult }
        await store.markDone(id, result: Demo.transcript.toResult(detail: .medium), audioFileName: Demo.audio(for: id))
        return id
    }
    #endif
}
