import Foundation
import UIKit

/// Конечный автомат диктовки: idle → recording → transcribing → idle.
///
/// Перенесён из macOS-версии вместе со счётчиком поколений `generation`:
/// любая смена состояния увеличивает его, и задача распознавания, захватившая
/// старое значение, не имеет права трогать автомат или отдавать текст.
/// Заменены только три вещи: вставка через CGEvent (её на iOS нет),
/// системные звуки и плавающая панель.
@MainActor
final class DictationController: ObservableObject {
    enum State: Equatable {
        case idle
        case recording(startedAt: Date)
        case transcribing
        case error(message: String)

        var isRecording: Bool {
            if case .recording = self { return true }
            return false
        }
    }

    @Published private(set) var state: State = .idle
    @Published var audioLevel: Float = 0
    /// Последний результат — его показывает экран диктовки.
    @Published private(set) var lastText: String?
    /// Готовность активного движка. Обновляется по событию, а не из тела вью:
    /// у сетевого движка внутри чтение Keychain, на каждый кадр это дорого.
    @Published private(set) var readiness: EngineReadiness = .preparing

    private let recorder = AudioRecorder()
    private let settings = SettingsStore.shared
    private let history = HistoryStore.shared
    private let stats = StatsStore.shared
    private var errorDismissTask: Task<Void, Never>?
    private var transcriptionTask: Task<Void, Never>?
    private var generation = 0
    private var origin: DictationOrigin = .inApp

    /// Минимальная длительность записи, ниже которой распознавание не зовём.
    private static let minDuration: TimeInterval = 0.4

    init() {
        DebugLog.write("— запуск —")
        DebugLog.startHeartbeat()
        recorder.onLevel = { [weak self] level in
            self?.audioLevel = level
        }
        // Прерывание звонком, смена маршрута, перестройка движка — все три
        // ведут сюда: запись честно завершается тем, что успели записать.
        recorder.onConfigurationChange = { [weak self] in
            guard let self, self.state.isRecording else { return }
            self.finishRecording()
        }
        // Просьбы от клавиатуры. Долетают, только пока приложение живо в фоне.
        KeyboardChannel.observe(KeyboardChannel.requestName) { [weak self] in
            DebugLog.write("пришла просьба начать")
            self?.startRecording(origin: .keyboard)
        }
        KeyboardChannel.observe(KeyboardChannel.stopName) { [weak self] in
            DebugLog.write("пришёл стоп, запись идёт: \(self?.state.isRecording == true)")
            guard let self, self.state.isRecording else { return }
            self.finishRecording()
        }
        #if DEBUG
        // Отладочный канал: прогон движка на синтезированной речи.
        KeyboardChannel.observe("com.pitenin.doka.debug.selftest") { [weak self] in
            guard let self else { return }
            Task {
                let result = await SelfTest.run(engineID: self.settings.engineID,
                                                phrase: "Проверка связи, раз два три")
                NSLog("[DOKA.selftest] %@", result)
                self.reportSelfTest(result)
            }
        }
        // Замер на записях из Documents/bench.
        KeyboardChannel.observe("com.pitenin.doka.debug.bench") { [weak self] in
            guard let self else { return }
            Task { self.reportSelfTest(await SelfTest.bench(engineID: self.settings.engineID)) }
        }
        #endif
    }

    // MARK: - Подготовка движка

    /// Готовит активный движок: качает языковые ассеты или модель, прогревает.
    /// Зовётся при старте приложения и при смене движка в настройках —
    /// без этого Apple-движок навсегда остаётся в состоянии «проверяю».
    func prepareActiveEngine() async {
        var engine = SpeechEngineFactory.engine(for: settings.engineID)
        readiness = engine.readiness

        // Движок может быть недоступен на этом устройстве: системного нет в
        // симуляторе и до iOS 26, локальные модели CoreML не читает в
        // симуляторе. Переезжаем на первый работающий, иначе приложение
        // встречает пользователя нерабочей кнопкой.
        if case .unsupported = readiness {
            let fallbacks = SpeechEngineID.allCases.filter { $0 != settings.engineID }
            for candidate in fallbacks {
                let alternative = SpeechEngineFactory.engine(for: candidate)
                if case .unsupported = alternative.readiness { continue }
                settings.engineID = candidate
                engine = alternative
                readiness = alternative.readiness
                break
            }
        }

        if case .ready = readiness { return }
        try? await engine.prepare()
        readiness = engine.readiness
    }

    // MARK: - Действия

    func toggle(origin: DictationOrigin = .inApp) {
        switch state {
        case .idle, .error:
            startRecording(origin: origin)
        case .recording:
            finishRecording()
        case .transcribing:
            break   // идёт распознавание — отмена отдельной кнопкой
        }
    }

    /// Завершить запись, если она идёт. Для внешнего управления по URL.
    func stopIfRecording() {
        guard state.isRecording else { return }
        finishRecording()
    }

    #if DEBUG
    /// Результат самопроверки показываем там же, где результат диктовки.
    func reportSelfTest(_ result: String) {
        lastText = result
    }
    #endif

    func cancel() {
        switch state {
        case .recording:
            recorder.cancelAndDelete()
            SoundPlayer.play(.cancel)
            transition(to: .idle)
        case .transcribing:
            transcriptionTask?.cancel()
            transcriptionTask = nil
            SoundPlayer.play(.cancel)
            transition(to: .idle)
        case .idle, .error:
            break
        }
    }

    // MARK: - Цикл записи

    private func startRecording(origin: DictationOrigin) {
        self.origin = origin

        let engine = SpeechEngineFactory.engine(for: settings.engineID)
        readiness = engine.readiness
        guard engine.readiness.isReady else {
            showError(EngineError.notReady(engine.readiness).localizedDescription)
            // Не готов — но, возможно, просто ещё не подготовлен: пробуем молча.
            Task { await prepareActiveEngine() }
            return
        }

        do {
            _ = try recorder.start()
            DebugLog.write("запись пошла")
        } catch {
            DebugLog.write("запись не стартовала: \(error as NSError)")
            showError(error.localizedDescription)
            return
        }
        SoundPlayer.play(.recordStart)
        transition(to: .recording(startedAt: Date()))
    }

    private func finishRecording() {
        guard state.isRecording else { return }
        guard let result = recorder.stop() else {
            showError(L("error.saveRecordingFailed"))
            return
        }
        SoundPlayer.play(.recordStop)

        guard result.duration >= Self.minDuration else {
            try? FileManager.default.removeItem(at: result.url)
            transition(to: .idle)
            return
        }

        let microphone = recorder.currentInputDeviceName
        let currentOrigin = origin
        transition(to: .transcribing)
        let gen = generation
        transcriptionTask = Task {
            await transcribeAndDeliver(url: result.url, duration: result.duration,
                                       speechDuration: result.speechDuration,
                                       microphone: microphone, origin: currentOrigin,
                                       generation: gen)
        }
    }

    private func transcribeAndDeliver(url: URL, duration: TimeInterval,
                                      speechDuration: TimeInterval,
                                      microphone: String?, origin: DictationOrigin,
                                      generation gen: Int) async {
        defer { try? FileManager.default.removeItem(at: url) }

        let language = settings.requestLanguage
        let engine = SpeechEngineFactory.engine(for: settings.engineID)

        // Копия без тишины — только для распознавания: история и статистика
        // работают с оригиналом. Обрезка — CPU-работа вне главного потока.
        var uploadURL = url
        if settings.silenceRemoval, engine.wantsSilenceRemoval {
            let trimmed = await Task.detached(priority: .userInitiated) {
                SilenceRemover.process(url)
            }.value
            guard generation == gen else {
                if let trimmed { try? FileManager.default.removeItem(at: trimmed) }
                return
            }
            if let trimmed { uploadURL = trimmed }
        }
        defer {
            if uploadURL != url { try? FileManager.default.removeItem(at: uploadURL) }
        }

        do {
            let started = Date()
            let output = try await engine.transcribe(wavURL: uploadURL, language: language)
            let transcriptionTime = Date().timeIntervalSince(started)
            guard generation == gen else { return }   // отменено пользователем

            let text = ReplacementEngine.apply(output.text, rules: settings.replacements)
            let recordID = UUID()
            if settings.saveHistory {
                history.add(id: recordID, text: text, duration: duration,
                            language: settings.language, speechDuration: speechDuration,
                            model: output.modelTag, provider: output.providerTag,
                            microphone: microphone, transcriptionTime: transcriptionTime,
                            audioFileName: nil)
                stats.record(text: text, duration: duration, speechDuration: speechDuration)
            }
            lastText = text
            TextDelivery.deliver(text, origin: origin)
            DebugLog.write("текст отдан, знаков: \(text.count), просила клавиатура: \(origin == .keyboard)")
            transition(to: .idle)
        } catch is CancellationError {
            return
        } catch {
            guard generation == gen else { return }
            DebugLog.write("распознавание не вышло: \(error as NSError)")
            TextDelivery.reportFailure(origin: origin)
            showError(error.localizedDescription)
        }
    }

    // MARK: - Состояния

    private func transition(to newState: State) {
        generation += 1
        errorDismissTask?.cancel()
        errorDismissTask = nil
        state = newState
        audioLevel = 0
        if case .idle = newState {
            // В режиме дежурства сессию держим: иначе процесс уснёт в фоне
            // и перестанет слышать клавиатуру.
            AudioSessionController.shared.deactivateIfPossible()
        }
    }

    private func showError(_ message: String) {
        SoundPlayer.play(.error)
        transition(to: .error(message: message))
        errorDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            if case .error = self?.state {
                self?.transition(to: .idle)
            }
        }
    }
}
