import SwiftUI
import UIKit

/// Клавиатура DOKA. Намеренно тонкая: ни записи, ни распознавания здесь нет
/// и быть не может, расширению запрещён микрофон, а память ограничена
/// десятками мегабайт. Вся работа идёт в приложении, сюда приходит готовый
/// текст. Вид рисует `KeyboardPanel`, порядок событий ведёт `KeyboardSession`.
final class KeyboardViewController: UIInputViewController {

    private var session = KeyboardSession()
    private var timeout: Task<Void, Never>?
    private let mailbox = KeyboardMailbox.shared
    private let shared = KeyboardShared.shared
    /// Срок дежурства, на котором DOKA не ответила.
    private var silentStandby: Date?
    /// Последняя вставка, её убирает кнопка отмены.
    private var inserted: KeyboardInsertion?
    private var isOnScreen = false
    /// Клавиатуру открыли глобусом ради текста команды: вставит и уступит
    /// место прежней.
    private var returnsAfterInsert = false
    private lazy var host = UIHostingController(rootView: panel)
    private lazy var height = view.heightAnchor.constraint(equalToConstant: KeyboardHeight.least)
    #if DEBUG
    private var drawnPhase: RecordButton.Phase?
    private var tracedSize = CGSize.zero
    #endif

    override func viewDidLoad() {
        super.viewDidLoad()
        // Панель занимает столько, сколько дали: своего размера она не просит.
        host.sizingOptions = []
        addChild(host)
        // Прозрачно до самого низа: стекло под клавиатуру кладёт система.
        view.backgroundColor = .clear
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        // Приоритет чуть ниже обязательного: при повороте и смене клавиатур
        // система на миг ставит свою высоту, и ограничения спорили бы.
        height.priority = .init(999)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            height
        ])
        host.didMove(toParent: self)

        _ = MissedForeground.shared
        #if DEBUG
        listenToScripts()
        #endif

        KeyboardChannel.observe(KeyboardChannel.startedName) { [weak self] in
            // Чужая запись (например, запущенная в самом приложении) нас не касается.
            guard let self, self.mailbox?.pendingRequest != nil else { return }
            self.handle(.started)
        }
        KeyboardChannel.observe(KeyboardChannel.repliedName) { [weak self] in
            self?.collectReply()
        }
        KeyboardChannel.observe(KeyboardChannel.commandName) { [weak self] in self?.followCommand() }
        KeyboardChannel.observe(KeyboardChannel.standbyName) { [weak self] in self?.show() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hasFullAccess, let mailbox, !mailbox.isKeyboardReady {
            try? mailbox.markKeyboardReady()
            KeyboardChannel.post(KeyboardChannel.readyName)
        }
        Haptics.isEnabled = shared?.haptics ?? true
        show()
    }

    /// Размер экрана известен только вместе с окном, а телефон ещё и поворачивают.
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        guard let screen = view.window?.windowScene?.screen else { return }
        let fitting = KeyboardHeight.fitting(screen: screen.bounds.size)
        if height.constant != fitting { height.constant = fitting }
    }

    /// Раньше этого момента поле ещё не подключено, и вставка пропала бы.
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isOnScreen = true
        MissedForeground.shared.catchUp()
        // Клавиатуру могли убрать или выгрузить, пока шло распознавание.
        // Берём только ответ на свою просьбу, буфер обмена не читаем.
        collectReply()
        if session.state == .transcribing, !session.followsCommand, mailbox?.pendingRequest == nil {
            // Ответ опоздал, пока клавиатура была спрятана.
            handle(.timedOut)
        }
        restartTimeout()
        followCommand(justOpened: true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isOnScreen = false
        returnsAfterInsert = false
        handle(.hidden)
        inserted = nil
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        checkInsertion()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        checkInsertion()
    }

    /// Поле или курсор сменились: убирать прежнюю вставку уже нельзя.
    private func checkInsertion() {
        if inserted?.isGone(document: textDocumentProxy.documentIdentifier,
                            context: textDocumentProxy.documentContextBeforeInput) == true { inserted = nil }
        show()
    }

    #if DEBUG
    // MARK: - Просьбы скриптов

    /// Запись рисуется без нажатий и без микрофона: так с Mac снимают
    /// настоящую клавиатуру на телефоне.
    private func listenToScripts() {
        for (name, phase) in [("recording", RecordButton.Phase.recording), ("transcribing", .transcribing), ("idle", nil)] {
            KeyboardChannel.observe("com.pitenin.doka.debug.keyboard.\(name)") { [weak self] in
                self?.drawnPhase = phase
                self?.show()
                KeyboardTrace.write("рисуем: \(name)")
            }
        }
        KeyboardChannel.observe("com.pitenin.doka.debug.keyboard.next") { [weak self] in self?.advanceToNextInputMode() }
        KeyboardTrace.write("загружена")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds.size != tracedSize else { return }
        tracedSize = view.bounds.size
        KeyboardTrace.write("вид \(tracedSize)")
    }
    #endif

    // MARK: - Диктовка

    private func start() {
        // Без полного доступа общая папка закрыта на запись.
        guard hasFullAccess else { return Haptics.play(.error) }
        Haptics.play(.start)
        inserted = nil
        returnsAfterInsert = false
        handle(.tap)
    }

    /// Диктовка по команде «Диктовать»: показать, а готовый текст вставить.
    ///
    /// ЛОВУШКА: спрятанная клавиатура ещё жива и слышит сигнал. Без проверки она
    /// забрала бы текст у той, что на экране, и вставила в никуда.
    private func followCommand(justOpened: Bool = false) {
        guard isOnScreen, hasFullAccess, let phase = mailbox?.takeCommand() else { return }
        switch phase {
        case .text(let text) where justOpened:
            // Уже вставили из буфера обмена, а клавиатуру открыли для другого.
            guard !KeyboardText.ends(textDocumentProxy.documentContextBeforeInput, with: text) else { return }
            returnsAfterInsert = true
        case .transcribing where justOpened: returnsAfterInsert = true
        case .recording, .failure: returnsAfterInsert = false
        case .text, .transcribing: break
        }
        handle(.command(phase))
    }

    /// Пауза даёт полю принять текст, иначе вместе с клавиатурой ушла бы и вставка.
    private func returnToPrevious() {
        returnsAfterInsert = false
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard let self, self.isOnScreen else { return }
            self.advanceToNextInputMode()
        }
    }

    /// ЛОВУШКА: спрятанная клавиатура слышит и этот сигнал. Она забрала бы ответ
    /// и вставила его в никуда.
    private func collectReply() {
        guard isOnScreen, let reply = mailbox?.takeReply() else { return }
        handle(.reply(reply))
    }

    private func handle(_ event: KeyboardSession.Event) {
        let before = session.state
        let command = session.handle(event)
        switch command {
        case .sendRequest:
            do {
                guard let mailbox else { throw CocoaError(.fileNoSuchFile) }
                try mailbox.placeRequest()
                KeyboardChannel.post(KeyboardChannel.requestName)
            } catch {
                _ = session.handle(.reply(.failure(L("keyboard.needsFullAccess"))))
                Haptics.play(.error)
            }
        case .sendStop:
            KeyboardChannel.post(KeyboardChannel.stopName)
        case .sendCancel:
            // Сначала забываем просьбу: ответ приложения об отмене уже не нужен.
            mailbox?.cancelRequest()
            KeyboardChannel.post(KeyboardChannel.cancelName)
        case .cancelRequest:
            mailbox?.cancelRequest()
            if session.message == .notResponding { silentStandby = shared?.standbyUntil }
            Haptics.play(.error)
        case .insert(let text):
            insert(text)
            Haptics.play(.success)
            if returnsAfterInsert { returnToPrevious() }
        case nil:
            if case .reply(.failure) = event { Haptics.play(.error) }
        }
        if session.state != before { restartTimeout() }
        show()
    }

    private func restartTimeout() {
        timeout?.cancel()
        guard let limit = session.timeout else { return }
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(limit))
            // Спрятанная не ждёт: ответ заберут, когда её снова откроют.
            guard !Task.isCancelled, let self, self.isOnScreen else { return }
            self.handle(.timedOut)
        }
    }

    // MARK: - Правка текста

    private func insert(_ text: String) {
        let ready = shared?.smartSpacing == false ? text
            : KeyboardText.joined(text, after: textDocumentProxy.documentContextBeforeInput)
        textDocumentProxy.insertText(ready)
        inserted = KeyboardInsertion(text: ready, document: textDocumentProxy.documentIdentifier,
                                     context: textDocumentProxy.documentContextBeforeInput)
    }

    private func type(_ text: String) {
        inserted = nil
        textDocumentProxy.insertText(text)
        show()
    }

    private func delete() {
        inserted = nil
        textDocumentProxy.deleteBackward()
        show()
    }

    /// Убирает последнюю вставку, если перед курсором до сих пор она.
    private func undo() {
        let isThere = inserted?.isStillThere(document: textDocumentProxy.documentIdentifier,
                                             context: textDocumentProxy.documentContextBeforeInput) ?? false
        let text = isThere ? inserted?.text ?? "" : ""
        inserted = nil
        for _ in text { textDocumentProxy.deleteBackward() }
        show()
    }

    // MARK: - Вид

    private func show() { host.rootView = panel }

    private var panel: KeyboardPanel {
        let status = status
        return KeyboardPanel(
            phase: phase, message: status.text, tone: status.tone, labels: Self.labels,
            hasLast: shared?.lastText != nil, canUndo: inserted != nil, showsGlobe: needsInputModeSwitchKey,
            wake: hasFullAccess && !isAwake ? (L("keyboard.wake"), KeyboardChannel.wakeURL) : nil,
            level: { Double(KeyboardLevel.shared?.value ?? 0) },
            actions: .init(start: { [weak self] in self?.start() },
                           stop: { [weak self] in Haptics.play(.stop); self?.handle(.tap) },
                           cancel: { [weak self] in
                               Haptics.play(.warning)
                               self?.returnsAfterInsert = false
                               self?.handle(.cancel)
                           },
                           type: { [weak self] in self?.type($0) },
                           delete: { [weak self] in self?.delete() },
                           insertLast: { [weak self] in
                               guard let self, let text = self.shared?.lastText else { return }
                               self.insert(text)
                               self.show()
                           },
                           undo: { [weak self] in self?.undo() },
                           globe: { [weak self] in self?.advanceToNextInputMode() }))
    }

    private var isAwake: Bool { shared?.isAwake(silent: silentStandby) ?? false }

    private var phase: RecordButton.Phase {
        #if DEBUG
        if let drawnPhase { return drawnPhase }
        #endif
        switch session.state {
        case .idle: return .idle
        // Капелька раскрывается сразу под пальцем, ответ приложения приходит
        // через доли секунды.
        case .starting, .recording: return .recording
        case .transcribing: return .transcribing
        }
    }

    private var status: (text: String, tone: KeyboardPanel.Tone) {
        guard hasFullAccess else { return (L("keyboard.needsFullAccess"), .warning) }
        switch session.message {
        case .none, .inserted, .cancelled, .notResponding:
            guard isAwake, let until = shared?.standbyUntil else { return (L("keyboard.asleep"), .warning) }
            return (L("keyboard.standby", until.formatted(date: .omitted, time: .shortened)), .ready)
        case .starting: return (L("keyboard.starting"), .normal)
        case .recording: return (L("keyboard.recording"), .normal)
        case .transcribing: return (L("keyboard.transcribing"), .normal)
        case .noText: return (L("keyboard.noText"), .warning)
        case .failed(let reason): return (reason, .warning)
        }
    }

    private static let labels = KeyboardPanel.Labels(
        record: .init(start: L("keyboard.dictate"), stop: L("keyboard.stop"), cancel: L("keyboard.cancel"),
                      transcribing: L("keyboard.transcribing")),
        last: L("keyboard.last"), undo: L("keyboard.undo"), space: L("keyboard.space"),
        newLine: L("keyboard.newLine"), delete: L("keyboard.delete"), globe: L("keyboard.globe"))
}

/// Строка из бандла клавиатуры: ядро приложения расширению недоступно.
private func L(_ key: String, _ args: CVarArg...) -> String {
    let text = NSLocalizedString(key, bundle: Bundle(for: KeyboardViewController.self), comment: "")
    return args.isEmpty ? text : String(format: text, arguments: args)
}
