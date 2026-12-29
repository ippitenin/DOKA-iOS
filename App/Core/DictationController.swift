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
    /// Один на процесс: команда «Диктовать» запускает приложение и без экрана.
    static let shared = DictationController()

    enum State: Equatable {
        case idle
        case recording(startedAt: Date)
        case transcribing
        case error(message: String)

        var isRecording: Bool {
            if case .recording = self { return true }
            return false
        }

        /// Идёт запись или распознавание.
        var isBusy: Bool { isRecording || self == .transcribing }
    }

    @Published private(set) var state: State = .idle
    @Published var audioLevel: Float = 0
    /// Последний результат — его показывает экран диктовки.
    @Published private(set) var lastText: String?
    /// Сколько диктовок приложение положило в буфер обмена. По смене числа
    /// экран показывает «Скопировано».
    @Published private(set) var copies = 0
    /// Готовность активного движка. Обновляется по событию, а не из тела вью:
    /// у сетевого движка внутри чтение Keychain, на каждый кадр это дорого.
    @Published private(set) var readiness: EngineReadiness
    /// DOKA открыли из клавиатуры, чтобы включить дежурство. Экран подсказывает
    /// вернуться туда, где писали.
    @Published private(set) var showsReturnHint = false

    private let recorder: AudioRecorder
    let standby: StandbyController
    private let island = LiveActivityController()
    private let settings = SettingsStore.shared
    private let history = HistoryStore.shared
    private let stats = StatsStore.shared
    private var errorDismissTask: Task<Void, Never>?
    private var transcriptionTask: Task<Void, Never>?
    private var generation = 0
    private var origin: DictationOrigin = .inApp
    /// Текст последней диктовки, его ждёт команда.
    private var delivered: String?
    private let result = CommandResult()

    /// Минимальная длительность записи, ниже которой распознавание не зовём.
    private static let minDuration: TimeInterval = 0.4

    init() {
        recorder = AudioRecorder()
        standby = StandbyController(microphone: recorder)
        // Сразу, до первого кадра: иначе при запуске мигала «Подготовка…».
        readiness = SpeechEngineFactory.engine(for: SettingsStore.shared.engineID).readiness
        DebugLog.write("— запуск —")
        DebugLog.startHeartbeat()
        recorder.onLevel = { [weak self] level in
            self?.audioLevel = level
            KeyboardLevel.shared?.value = level
        }
        recorder.onPause = { [weak self] in
            DebugLog.write("тишина, заканчиваем сами")
            self?.finishRecording()
        }
        // Прерывание звонком, смена маршрута, перестройка движка — все три
        // ведут сюда: запись честно завершается тем, что успели записать.
        recorder.onConfigurationChange = { [weak self] in
            guard let self else { return }
            if self.state.isRecording { self.finishRecording() }
            self.standby.microphoneLost()
        }
        AudioSessionController.shared.onInterruptionEnded = { [weak self] in
            self?.standby.microphoneReturned()
        }
        // Процесс только запустился, прежний срок уже неправда.
        KeyboardShared.shared?.standbyUntil = nil
        KeyboardMailbox.shared?.forgetCommand()
        standby.onChange = { [weak self] until in
            KeyboardShared.shared?.standbyUntil = until
            KeyboardChannel.post(KeyboardChannel.standbyName)
            guard let self else { return }
            self.island.update(state: self.state, standbyUntil: until)
        }
        // Дежурство кончилось в фоне — модель в памяти больше не нужна.
        standby.onEnd = {
            if UIApplication.shared.applicationState == .background { SpeechEngineFactory.releaseAll() }
        }
        // Просьбы от клавиатуры. Долетают, только пока приложение не спит.
        KeyboardChannel.observe(KeyboardChannel.requestName) { [weak self] in
            let request = KeyboardMailbox.shared?.freshRequest()
            DebugLog.write("пришла просьба начать, свежая: \(request != nil)")
            // Просроченная просьба дошла при пробуждении: клавиатура её уже
            // не ждёт, а запись без спроса включаться не должна.
            guard let request else { return }
            self?.startRecording(origin: .keyboard(request: request))
        }
        KeyboardChannel.observe(KeyboardChannel.stopName) { [weak self] in
            guard let self else { return }
            DebugLog.write("пришёл стоп, запись идёт: \(self.state.isRecording)")
            switch self.state {
            case .recording: self.finishRecording()
            case .transcribing: break
            case .idle, .error:
                // Записи нет, а клавиатура ждёт текста.
                TextDelivery.reportFailure(L("error.recordingStartFailed"),
                                           origin: .keyboard(request: KeyboardMailbox.shared?.pendingRequest))
            }
        }
        KeyboardChannel.observe(KeyboardChannel.cancelName) { [weak self] in
            guard let self, self.origin != .inApp else { return }
            DebugLog.write("клавиатура отменила диктовку")
            self.cancel()
        }
        DictationCommandCenter.commands = self
        #if DEBUG
        // Готовый результат на экране диктовки, для scripts/screenshots.sh.
        showDemoState(Demo.state)
        if let phase = Demo.island {
            // Показать остров можно, только когда приложение уже на экране.
            Task {
                try? await Task.sleep(for: .seconds(1))
                island.show(phase)
            }
        }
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
        // Та же диктовка, что просит клавиатура, но без ящика: для проверки
        // из скрипта и с Mac.
        KeyboardChannel.observe("com.pitenin.doka.debug.dictate") { [weak self] in
            DebugLog.write("пришла отладочная просьба начать")
            self?.startRecording(origin: .keyboard(request: nil))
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
    /// Whisper весит 1,6 ГБ, поэтому качается только по кнопке (`download`).
    func prepareActiveEngine(download: Bool = false) async {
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
        if case .needsDownload = readiness, engine.id == .whisperKit, !download { return }
        // Ход загрузки движок сам не публикует, поэтому спрашиваем его.
        let progress = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(300))
                readiness = engine.readiness
            }
        }
        defer { progress.cancel() }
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

    /// Пришли из клавиатуры включить дежурство. Микрофон включит выход на
    /// экран: пока идёт открытие, iOS его ещё не даёт.
    func wakeForKeyboard() {
        settings.keepAlive = true
        if UIApplication.shared.applicationState == .active { standby.resume() }
        showsReturnHint = true
        Task {
            try? await Task.sleep(for: .seconds(8))
            showsReturnHint = false
        }
    }

    #if DEBUG
    /// Нарисованное состояние для снимков экрана: микрофон не включается,
    /// голос изображает синус.
    private func showDemoState(_ name: String?) {
        switch name {
        case "recording": transition(to: .recording(startedAt: Date().addingTimeInterval(-12)))
        case "transcribing": transition(to: .transcribing)
        case "error": transition(to: .error(message: L("error.emptyText")))
        default: return
        }
        drawDemoVoice()
    }

    private func drawDemoVoice() {
        Task { [weak self] in
            var time = 0.0
            while let self, self.state.isBusy {
                self.audioLevel = Float(0.62 + 0.3 * sin(time * 5) * sin(time * 1.7))
                time += 1 / 30
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    /// Диктовка для тестов интерфейса: те же состояния и та же отдача.
    private func finishDemoRecording() {
        Haptics.play(.stop)
        transition(to: .transcribing)
        let gen = generation
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard generation == gen else { return }
            if Demo.fails { return fail(L("error.emptyText"), origin: .inApp) }
            lastText = Demo.text
            copies += 1
            Haptics.play(.success)
            transition(to: .idle)
        }
    }

    /// Результат самопроверки показываем там же, где результат диктовки.
    func reportSelfTest(_ result: String) {
        lastText = result
    }
    #endif

    func cancel() {
        switch state {
        case .recording:
            recorder.cancelAndDelete()
        case .transcribing:
            transcriptionTask?.cancel()
            transcriptionTask = nil
        case .idle, .error:
            return
        }
        TextDelivery.reportFailure(L("error.cancelled"), origin: origin)
        feel(.warning, origin)
        transition(to: .idle)
    }

    // MARK: - Цикл записи

    private func startRecording(origin: DictationOrigin) {
        switch state {
        case .idle, .error: break
        case .recording, .transcribing:
            TextDelivery.reportFailure(L("error.busy"), origin: origin)
            return
        }
        self.origin = origin
        delivered = nil
        // Прошлый текст, за которым не пришли, уже не нужен.
        KeyboardMailbox.shared?.forgetCommand()
        RecordingPlayer.shared.stop()
        // Толчок до открытия файла, чтобы не попасть в запись. В клавиатуре
        // отдачей занимается она сама: приложение в это время в фоне.
        feel(.start, origin)
        #if DEBUG
        if Demo.isOn {
            transition(to: .recording(startedAt: Date()))
            return drawDemoVoice()
        }
        #endif

        let engine = SpeechEngineFactory.engine(for: settings.engineID)
        readiness = engine.readiness
        guard engine.readiness.isReady else {
            fail(EngineError.notReady(engine.readiness).localizedDescription, origin: origin)
            // Не готов — но, возможно, просто ещё не подготовлен: пробуем молча.
            Task { await prepareActiveEngine() }
            return
        }

        do {
            _ = try recorder.start(stopsOnPause: origin == .command && settings.stopsOnPause)
            DebugLog.write("запись пошла")
        } catch {
            DebugLog.write("запись не стартовала: \(error as NSError)")
            fail(error.localizedDescription, origin: origin)
            return
        }
        TextDelivery.confirmStart(origin: origin)
        standby.extend()
        transition(to: .recording(startedAt: Date()))
    }

    private func finishRecording() {
        guard state.isRecording else { return }
        #if DEBUG
        if Demo.isOn { return finishDemoRecording() }
        #endif
        guard let result = recorder.stop() else {
            fail(L("error.saveRecordingFailed"), origin: origin)
            return
        }
        SoundPlayer.play(.recordStop)
        feel(.stop, origin)

        guard result.duration >= Self.minDuration else {
            try? FileManager.default.removeItem(at: result.url)
            TextDelivery.reportFailure(L("error.tooShort"), origin: origin)
            transition(to: .idle)
            return
        }

        TextDelivery.reportTranscribing(origin: origin)
        let microphone = recorder.currentInputDeviceName
        let currentOrigin = origin
        transition(to: .transcribing)
        let gen = generation
        // Без дежурства свёрнутое приложение уснуло бы, не дослушав.
        let background = UIApplication.shared.beginBackgroundTask(withName: "transcribe")
        transcriptionTask = Task {
            defer { UIApplication.shared.endBackgroundTask(background) }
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

        // Звук для истории сжимается, пока идёт распознавание. Исходный файл
        // удалится на выходе, поэтому сжатие дожидаемся в любом случае.
        let recordID = UUID()
        let keepsAudio = settings.saveHistory && settings.saveAudio
        async let encodedAudio = keepsAudio ? AudioStore.shared.encode(wavURL: url, recordID: recordID) : nil

        do {
            let started = Date()
            let output = try await engine.transcribe(wavURL: uploadURL, language: language)
            let transcriptionTime = Date().timeIntervalSince(started)
            guard generation == gen else { return await discard(encodedAudio) }   // отменено пользователем

            let text = ReplacementEngine.apply(output.text, rules: settings.activeReplacements)
            let audioFileName = await encodedAudio
            guard generation == gen else { return await discard(audioFileName) }
            if settings.saveHistory {
                history.add(id: recordID, text: text, duration: duration,
                            language: settings.language, speechDuration: speechDuration,
                            model: output.modelTag, provider: output.providerTag,
                            microphone: microphone, transcriptionTime: transcriptionTime,
                            audioFileName: audioFileName)
                stats.record(text: text, duration: duration, speechDuration: speechDuration)
            }
            lastText = text
            if settings.saveHistory { KeyboardShared.shared?.lastText = text }
            let copied = TextDelivery.deliver(text, origin: origin)
            // С клавиатуры текст уже в поле, копировать его незачем.
            if !origin.isKeyboard { delivered = text }
            if copied { copies += 1 }
            feel(.success, origin)
            island.show(text: text, copied: copied)
            standby.extend()
            DebugLog.write("текст отдан, знаков: \(text.count), просила клавиатура: \(origin.isKeyboard)")
            transition(to: .idle)
        } catch is CancellationError {
            await discard(encodedAudio)
        } catch {
            await discard(encodedAudio)
            guard generation == gen else { return }
            DebugLog.write("распознавание не вышло: \(error as NSError), "
                + String(format: "запись %.1f с, речи %.1f с", duration, speechDuration))
            fail(error.localizedDescription, origin: origin)
        }
    }

    /// Диктовка не состоялась, её звук хранить незачем.
    private func discard(_ audioFileName: String?) async {
        if let audioFileName { AudioStore.shared.removeFile(named: audioFileName) }
    }

    // MARK: - Состояния

    private func transition(to newState: State) {
        generation += 1
        errorDismissTask?.cancel()
        errorDismissTask = nil
        state = newState
        audioLevel = 0
        KeyboardLevel.shared?.value = 0
        if case .idle = newState {
            // Сессию дежурства этот вызов не трогает.
            AudioSessionController.shared.deactivateIfPossible()
        }
        island.update(state: newState, standbyUntil: standby.activeUntil)
        guard !newState.isBusy else { return }
        result.finish(delivered)
        if origin == .command { keepAwakeForOutcome() }
    }

    /// Отдача для диктовки из приложения и по команде. В клавиатуре ею
    /// занимается она сама.
    private func feel(_ event: Haptics.Event, _ origin: DictationOrigin) {
        guard !origin.isKeyboard else { return }
        if UIApplication.shared.applicationState == .background {
            Haptics.playInBackground(event)
        } else {
            Haptics.play(event)
        }
    }

    /// Неудача: ошибку видно на экране, а клавиатура, если просила она, узнаёт
    /// причину и перестаёт ждать.
    private func fail(_ message: String, origin: DictationOrigin) {
        TextDelivery.reportFailure(message, origin: origin)
        feel(.error, origin)
        showError(message)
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

// MARK: - Команда «Диктовать»

extension DictationController: DictationCommands {
    /// iOS даёт команде около полуминуты, потом обрывает. Опоздавший текст
    /// останется в истории и у клавиатуры.
    private static let patience: Duration = .seconds(25)

    func runDictateCommand(openApp: () async throws -> Void) async throws -> DictationOutcome {
        DebugLog.write("команда «Диктовать», состояние: \(state), на экране: \(isOnScreen)")
        switch state {
        case .recording, .transcribing: return .finished(await stopCommand())
        case .idle, .error:
            try await startByCommand(openApp: openApp)
            return .started(stopsItself: state.isRecording && settings.stopsOnPause)
        }
    }

    func awaitText(hasTime: Bool) async -> String? {
        guard state.isBusy else { return delivered }
        return await result.wait(limit: hasTime ? nil : Self.patience)
    }

    @discardableResult
    func stopCommand() async -> String? {
        finishRecording()
        let text = await awaitText(hasTime: false)
        DebugLog.write("команда отдаёт текст, знаков: \(text?.count ?? 0)")
        return text
    }

    func cancelCommand() { cancel() }

    func endStandbyCommand() {
        settings.keepAlive = false
        standby.stop()
    }

    private var isOnScreen: Bool { UIApplication.shared.applicationState != .background }

    private func startByCommand(openApp: () async throws -> Void) async throws {
        // Приложение могло только что запуститься, движок ещё не поднят.
        await prepareActiveEngine()
        // Без острова iOS записи из фона не даст, а про микрофон спросить
        // можно только на экране.
        if !isOnScreen, !island.isAllowed || !SetupStatus.shared.microphoneGranted { try await openApp() }
        startByCommand()
        guard case .error = state, !isOnScreen else { return }
        DebugLog.write("из фона запись не началась, открываем DOKA")
        try await openApp()
        startByCommand()
    }

    private func startByCommand() {
        // Остров раньше микрофона: в фоне iOS проверяет, что он показан.
        if !isOnScreen { island.show(.recording(since: Date())) }
        // Микрофон уже разрешён командой, заодно возвращаем дежурство.
        if settings.keepAlive, !standby.isActive { standby.resume() }
        startRecording(origin: .command)
    }

    /// Диктовка кончилась, а итог ещё должен повисеть на острове. Без дежурства
    /// iOS усыпила бы приложение, и он застыл бы там.
    private func keepAwakeForOutcome() {
        guard !standby.isActive else { return }
        let background = UIApplication.shared.beginBackgroundTask(withName: "outcome")
        Task {
            await errorDismissTask?.value
            await island.waitForOutcome()
            UIApplication.shared.endBackgroundTask(background)
        }
    }
}
