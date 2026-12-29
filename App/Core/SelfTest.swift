#if DEBUG
import AVFoundation
import Foundation

/// Проверка тракта распознавания без микрофона: синтезируем речь системным
/// голосом, прогоняем её через активный движок и смотрим, что вернулось.
///
/// Нужна потому, что симулятор берёт звук с микрофона Mac, и проверить
/// движок «вживую» из скрипта иначе нечем. В релизной сборке этого кода нет.
enum SelfTest {
    static let phrase = "Проверка связи, раз два три"

    static func run(engineID: SpeechEngineID, phrase: String) async -> String {
        do {
            let url = try await wav(speaking: phrase)
            defer { try? FileManager.default.removeItem(at: url) }

            let engine = await SpeechEngineFactory.engine(for: engineID)
            try await engine.prepare()
            let output = try await engine.transcribe(wavURL: url, language: "ru")
            return "OK: «\(output.text)»"
        } catch {
            return "FAIL: \(error.localizedDescription)"
        }
    }

    /// Синтезированная фраза в формате движков: WAV 16 кГц mono. Файл удаляет
    /// вызывающий.
    static func wav(speaking phrase: String) async throws -> URL {
        let spoken = try await synthesize(phrase)
        defer { try? FileManager.default.removeItem(at: spoken) }
        return try await AudioFileDecoder.decodeToWav(spoken).url
    }

    /// Замер на своих записях: все WAV из Documents/bench через активный
    /// движок. Время, память и текст ложатся рядом в result.tsv. Записи на
    /// телефон кладёт и забирает `xcrun devicectl device copy`.
    static func bench(engineID: SpeechEngineID) async -> String {
        let folder = URL.documentsDirectory.appendingPathComponent("bench", isDirectory: true)
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "wav" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let engine = await SpeechEngineFactory.engine(for: engineID)
        await engine.release()
        let memoryBefore = memoryMB()
        let loadStarted = Date()
        do { try await engine.prepare() } catch { return "FAIL: \(error.localizedDescription)" }
        var lines = ["загрузка\t\(milliseconds(since: loadStarted))\t\(memoryBefore)→\(memoryMB()) МБ\t"]
        for file in files {
            let started = Date()
            var text = ""
            do { text = try await engine.transcribe(wavURL: file, language: nil).text } catch {
                text = "FAIL: \(error.localizedDescription)"
            }
            lines.append("\(file.lastPathComponent)\t\(milliseconds(since: started))\t\(memoryMB()) МБ\t\(text)")
        }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent("result.tsv"),
                                                 atomically: true, encoding: .utf8)
        return "OK: файлов \(files.count), \(lines[0])"
    }

    private static func milliseconds(since start: Date) -> Int { Int(Date().timeIntervalSince(start) * 1000) }

    /// Память процесса так, как её считает iOS, когда решает, кого закрыть.
    private static func memoryMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    private enum SynthesisError: LocalizedError {
        case noVoice, timedOut

        var errorDescription: String? {
            switch self {
            case .noVoice: return "нет русского голоса"
            case .timedOut: return "синтез речи не ответил"
            }
        }
    }

    /// Пишет синтезированную речь в файл. `write` отдаёт буферы порциями,
    /// поэтому файл создаём по формату первого буфера. Там, где голоса нет
    /// (серверы сборки), синтезатор может не ответить вовсе, поэтому ждём не
    /// дольше двадцати секунд.
    @MainActor
    private static func synthesize(_ text: String) async throws -> URL {
        guard let voice = AVSpeechSynthesisVoice(language: "ru-RU") else { throw SynthesisError.noVoice }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = 0.45

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("doka-selftest-\(UUID().uuidString).caf")
        let recording = Recording(url: url)
        let synthesizer = AVSpeechSynthesizer()

        return try await withCheckedThrowingContinuation { continuation in
            recording.continuation = continuation
            synthesizer.write(utterance) { recording.accept($0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                recording.finish(.failure(SynthesisError.timedOut))
                // Держим синтезатор живым до конца ожидания.
                _ = synthesizer
            }
        }
    }

    /// Буферы приходят на чужом потоке, ожидание кончается на главном:
    /// продолжить ожидающую задачу можно ровно один раз.
    private final class Recording: @unchecked Sendable {
        var continuation: CheckedContinuation<URL, Error>?
        private let url: URL
        private let lock = NSLock()
        private var file: AVAudioFile?

        init(url: URL) {
            self.url = url
        }

        func accept(_ buffer: AVAudioBuffer) {
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            guard pcm.frameLength > 0 else { return finish(.success(url)) }
            do {
                if file == nil { file = try AVAudioFile(forWriting: url, settings: pcm.format.settings) }
                try file?.write(from: pcm)
            } catch {
                finish(.failure(error))
            }
        }

        func finish(_ result: Result<URL, Error>) {
            lock.lock()
            let waiting = continuation
            continuation = nil
            lock.unlock()
            if case .success = result { file = nil }
            waiting?.resume(with: result)
        }
    }
}
#endif
