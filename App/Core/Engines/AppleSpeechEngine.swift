import AVFoundation
import Foundation
import Speech

/// Системное распознавание на устройстве (iOS 26+): бесплатно, без сети.
/// Русского в `SpeechTranscriber` нет (список локалей macOS 27.2, 29.12.2026),
/// для него — `TinyASREngine`. Языковую модель качает и хранит сама система —
/// ни наших мегабайт, ни нашей памяти.
@available(iOS 26.0, *)
@MainActor
final class AppleSpeechEngine: SpeechEngine {
    let id: SpeechEngineID = .appleSpeech

    private var installedLocales: [Locale] = []
    private var localesLoaded = false
    private var downloadProgress: Double?
    private var lastFailure: String?
    private var reservedLocale: Locale?

    var readiness: EngineReadiness {
        guard SpeechTranscriber.isAvailable else {
            return .unsupported(L("error.appleSpeechUnavailable"))
        }
        if let lastFailure { return .failed(lastFailure) }
        if let downloadProgress { return .downloading(downloadProgress) }
        guard localesLoaded else { return .preparing }
        return installedLocales.isEmpty ? .needsDownload : .ready
    }

    /// Доступность движка на этом устройстве. В симуляторе — всегда false.
    static var isSupportedHere: Bool {
        get async {
            guard SpeechTranscriber.isAvailable else { return false }
            return await !SpeechTranscriber.supportedLocales.isEmpty
        }
    }

    /// Скачивает языковые ассеты, если их ещё нет. Идемпотентно.
    func prepare() async throws {
        lastFailure = nil
        guard await Self.isSupportedHere else {
            localesLoaded = true
            throw EngineError.notReady(.unsupported(L("error.appleSpeechUnavailable")))
        }
        guard let locale = await Self.resolveLocale(for: SettingsStore.shared.requestLanguage) else {
            lastFailure = L("error.localeUnsupported")
            throw EngineError.notReady(.failed(L("error.localeUnsupported")))
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)

        // Локаль нужно закрепить за приложением, иначе система не отдаёт даже
        // статус загрузки: «... is not subscribed to transcription.ru».
        // Резервов ограниченное число, поэтому прошлый язык освобождаем.
        if reservedLocale != locale {
            if let previous = reservedLocale {
                _ = await AssetInventory.release(reservedLocale: previous)
            }
            do {
                _ = try await AssetInventory.reserve(locale: locale)
                reservedLocale = locale
            } catch {
                lastFailure = error.localizedDescription
                throw EngineError.underlying(error)
            }
        }

        let status = await AssetInventory.status(forModules: [transcriber])
        if status != .installed {
            do {
                if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                    downloadProgress = 0
                    try await request.downloadAndInstall()
                    downloadProgress = nil
                }
            } catch {
                downloadProgress = nil
                lastFailure = error.localizedDescription
                throw EngineError.underlying(error)
            }
        }
        installedLocales = await SpeechTranscriber.installedLocales
        localesLoaded = true
    }

    func transcribe(wavURL: URL, language: String?) async throws -> DictationOutput {
        guard let locale = await Self.resolveLocale(for: language) else {
            throw EngineError.notReady(.failed(L("error.localeUnsupported")))
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        let analyzer = SpeechAnalyzer(modules: [transcriber])

        // Результаты читаем параллельно с анализом: последовательность живёт,
        // пока анализатор не завершит вход.
        let collector = Task { () -> String in
            var pieces: [String] = []
            for try await result in transcriber.results {
                pieces.append(String(result.text.characters))
            }
            return pieces.joined()
        }

        do {
            let file = try AVAudioFile(forReading: wavURL)
            let stream = try Self.makeInputStream(from: file)
            _ = try await analyzer.analyzeSequence(stream)
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            collector.cancel()
            throw EngineError.underlying(error)
        }

        let text = try await collector.value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw EngineError.emptyResult }

        return DictationOutput(
            text: text,
            detectedLanguage: locale.identifier,
            modelTag: "apple-speechtranscriber",
            providerTag: "apple"
        )
    }

    func release() {
        installedLocales = []
        localesLoaded = false
        if let reservedLocale {
            let locale = reservedLocale
            self.reservedLocale = nil
            Task { _ = await AssetInventory.release(reservedLocale: locale) }
        }
    }

    // MARK: - Вспомогательное

    /// Читает файл кусками и отдаёт анализатору. WAV диктовки короткий,
    /// поэтому хватает простого последовательного чтения.
    private static func makeInputStream(from file: AVAudioFile) throws -> AsyncStream<AnalyzerInput> {
        let format = file.processingFormat
        let frameCount: AVAudioFrameCount = 8192
        return AsyncStream { continuation in
            while file.framePosition < file.length {
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { break }
                do {
                    try file.read(into: buffer)
                } catch {
                    break
                }
                if buffer.frameLength == 0 { break }
                continuation.yield(AnalyzerInput(buffer: buffer))
            }
            continuation.finish()
        }
    }

    /// Подбор поддерживаемой локали.
    ///
    /// Наивное `Locale.current` не годится: у телефона с русским языком и
    /// американским регионом это «ru_US», а движок знает только «ru_RU» —
    /// отсюда «Unable to reserve unsupported locale». Поэтому сначала просим
    /// систему подобрать эквивалент, потом ищем любую локаль того же языка.
    private static func resolveLocale(for language: String?) async -> Locale? {
        let requested: Locale
        if let language, language != "auto" {
            requested = Locale(identifier: language)
        } else {
            requested = Locale.current
        }
        if let match = await SpeechTranscriber.supportedLocale(equivalentTo: requested) {
            return match
        }
        let code = requested.language.languageCode?.identifier
        let supported = await SpeechTranscriber.supportedLocales
        return supported.first { $0.language.languageCode?.identifier == code }
    }
}
