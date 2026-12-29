import Foundation
import UIKit

/// Громкость голоса для капельки и свечения, 0…1.
@MainActor
final class VoiceLevel: ObservableObject {
    @Published var value: Float = 0
}

/// Конечный автомат диктовки: idle → recording → transcribing → idle.
///
/// Перенесён из macOS-версии вместе со счётчиком поколений `generation`:
/// любая смена состояния увеличивает его, и задача распознавания, захватившая
/// старое значение, не имеет права трогать автомат или отдавать текст.
///
/// Здесь только сам цикл. Просьбы клавиатуры, команда «Диктовать» и отладочный
/// показ лежат в соседних файлах `DictationController+….swift`.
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
    /// Отдельно от остального: уровень меняется 47 раз в секунду, и подписка на
    /// него перерисовывала бы всё приложение.
    let voice = VoiceLevel()
    /// Последний результат — его показывает экран диктовки.
    @Published private(set) var lastText: String?
    /// Сколько диктовок приложение положило в буфер обмена. По смене числа
    /// экран показывает «Скопировано».
    @Published private(set) var copies = 0
    /// DOKA открыли из клавиатуры, чтобы включить дежурство.
    @Published var wake: KeyboardWake = .none

    let standby: StandbyController
    let island = LiveActivityController()
    let settings = SettingsStore.shared
    let engine = ActiveEngine.shared
    private let recorder: AudioRecorder
    private let history = HistoryStore.shared
    private let stats = StatsStore.shared
    private(set) var errorDismissTask: Task<Void, Never>?
    private var transcriptionTask: Task<Void, Never>?
    private(set) var generation = 0
    private(set) var origin: DictationOrigin = .inApp
    /// Текст последней диктовки, его ждёт команда.
    private(set) var delivered: String?
    let result = CommandResult()

    /// Минимальная длительность записи, ниже которой распознавание не зовём.
    private static let minDuration: TimeInterval = 0.4

    init() {
        recorder = AudioRecorder()
        standby = StandbyController(microphone: recorder)
        DebugLog.write("— запуск —")
        DebugLog.startHeartbeat()
        AudioRecorder.removeLeftovers()
        recorder.onLevel = { [weak self] level in
            self?.voice.value = level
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
        // Удалённая диктовка не должна оставаться на главной.
        history.onForget = { [weak self] texts in
            guard let self, let lastText = self.lastText, texts?.contains(lastText) ?? true else { return }
            self.lastText = nil
        }
        followStandby()
        listenToKeyboard()
        DictationCommandCenter.commands = self
        #if DEBUG
        listenToScripts()
        #endif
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

    func startRecording(origin: DictationOrigin) {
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
        if Demo.isOn { return startDemoRecording() }
        #endif

        engine.refresh()
        guard engine.readiness.isReady else {
            fail(EngineError.notReady(engine.readiness).localizedDescription, origin: origin)
            // Не готов — но, возможно, просто ещё не подготовлен: пробуем молча.
            Task { await engine.prepare() }
            return
        }

        do {
            try recorder.start(stopsOnPause: origin == .command && settings.stopsOnPause)
            DebugLog.write("запись пошла")
        } catch {
            DebugLog.write("запись не стартовала: \(error as NSError)")
            fail(error.localizedDescription, origin: origin)
            return
        }
        // Дежурство продлеваем после: иначе остров успел бы мигнуть «дежурю».
        transition(to: .recording(startedAt: Date()))
        standby.extend()
        // Модель грузится, пока человек говорит, и текст не ждёт её в конце.
        Task { try? await engine.current.prepare() }
    }

    func finishRecording() {
        guard state.isRecording else { return }
        #if DEBUG
        if Demo.isOn { return finishDemoRecording() }
        #endif
        guard let result = recorder.stop() else {
            fail(L("error.saveRecordingFailed"), origin: origin)
            return
        }
        guard result.duration >= Self.minDuration else {
            try? FileManager.default.removeItem(at: result.url)
            return fail(L("error.tooShort"), origin: origin)
        }
        SoundPlayer.play(.recordStop)
        feel(.stop, origin)

        let microphone = recorder.currentInputDeviceName
        let currentOrigin = origin
        transition(to: .transcribing)
        let gen = generation
        // Без дежурства свёрнутое приложение уснуло бы, не дослушав.
        let background = BackgroundTime("transcribe")
        transcriptionTask = Task {
            defer { background.end() }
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
        let engine = engine.current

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
            guard generation == gen else { return AudioStore.shared.removeFile(named: await encodedAudio) }   // отменено пользователем

            let text = ReplacementEngine.apply(output.text, rules: settings.activeReplacements)
            let audioFileName = await encodedAudio
            guard generation == gen else { return AudioStore.shared.removeFile(named: audioFileName) }
            if settings.saveHistory {
                history.add(id: recordID, text: text, duration: duration,
                            language: settings.language, speechDuration: speechDuration,
                            model: output.modelTag, provider: output.engine.tag,
                            microphone: microphone, transcriptionTime: transcriptionTime,
                            audioFileName: audioFileName)
                stats.record(text: text, duration: duration, speechDuration: speechDuration)
            }
            KeyboardShared.shared?.lastText = settings.saveHistory ? text : nil
            let copied = TextDelivery.deliver(text, origin: origin)
            show(text: text, copied: copied)
            // С клавиатуры текст уже в поле, копировать его незачем.
            if !origin.isKeyboard { delivered = text }
            feel(.success, origin)
            island.show(text: text, copied: copied)
            standby.extend()
            DebugLog.write("текст отдан, знаков: \(text.count), просила клавиатура: \(origin.isKeyboard)")
            transition(to: .idle)
        } catch is CancellationError {
            AudioStore.shared.removeFile(named: await encodedAudio)
        } catch {
            AudioStore.shared.removeFile(named: await encodedAudio)
            guard generation == gen else { return }
            DebugLog.write("распознавание не вышло: \(error as NSError), "
                + String(format: "запись %.1f с, речи %.1f с", duration, speechDuration))
            fail(error.localizedDescription, origin: origin)
        }
    }


    // MARK: - Состояния

    var isOnScreen: Bool { UIApplication.shared.applicationState != .background }

    /// Свёрнутому приложению без дежурства модель в памяти ни к чему: на телефоне
    /// память отбирают жёстче, чем на Mac, и начинают с тяжёлых.
    func releaseEnginesIfUnused() {
        guard !isOnScreen, !standby.isActive, !state.isBusy else { return }
        SpeechEngineFactory.releaseAll()
    }

    /// Готовый текст на главной.
    func show(text: String, copied: Bool) {
        lastText = text
        if copied { copies += 1 }
    }

    func transition(to newState: State) {
        generation += 1
        errorDismissTask?.cancel()
        errorDismissTask = nil
        state = newState
        voice.value = 0
        KeyboardLevel.shared?.value = 0
        if case .idle = newState {
            AudioSessionController.shared.release(.recording)
        }
        TextDelivery.report(newState, origin: origin)
        island.update(state: newState, standbyUntil: standby.activeUntil)
        guard !newState.isBusy else { return }
        result.finish(delivered)
        releaseEnginesIfUnused()
        if origin == .command { keepAwakeForOutcome() }
    }

    /// Отдача для диктовки из приложения и по команде. В клавиатуре ею
    /// занимается она сама.
    private func feel(_ event: Haptics.Event, _ origin: DictationOrigin) {
        guard !origin.isKeyboard else { return }
        isOnScreen ? Haptics.play(event) : Haptics.playInBackground(event)
    }

    /// Неудача: ошибку видно на экране, а клавиатура, если просила она, узнаёт
    /// причину и перестаёт ждать.
    func fail(_ message: String, origin: DictationOrigin) {
        self.origin = origin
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
