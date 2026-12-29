import UIKit

/// Клавиатура DOKA. Намеренно тонкая: ни записи, ни распознавания здесь нет
/// и быть не может — расширению запрещён микрофон, а лимит памяти у него
/// в десятки мегабайт. Вся работа идёт в приложении, сюда приходит готовый текст.
final class KeyboardViewController: UIInputViewController {

    private let statusLabel = UILabel()
    private var session = KeyboardSession()
    private var timeout: Task<Void, Never>?
    private let mailbox = KeyboardMailbox.shared

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()

        KeyboardChannel.observe(KeyboardChannel.startedName) { [weak self] in
            // Чужая запись (например, запущенная в самом приложении) нас не касается.
            guard let self, self.mailbox?.pendingRequest != nil else { return }
            self.handle(.started)
        }
        KeyboardChannel.observe(KeyboardChannel.repliedName) { [weak self] in
            self?.collectReply()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hasFullAccess, let mailbox, !mailbox.isKeyboardReady {
            try? mailbox.markKeyboardReady()
            KeyboardChannel.post(KeyboardChannel.readyName)
        }
        // Клавиатуру могли убрать или выгрузить, пока шло распознавание.
        // Берём только ответ на свою просьбу, буфер обмена не читаем.
        collectReply()
        show()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        handle(.hidden)
    }

    // MARK: - Действия

    @objc private func tapMicrophone() {
        // Без полного доступа общая папка закрыта на запись.
        guard hasFullAccess else {
            statusLabel.text = Self.L("keyboard.needsFullAccess")
            return
        }
        handle(.tap)
    }

    @objc private func tapNextKeyboard() {
        advanceToNextInputMode()
    }

    @objc private func tapDelete() {
        textDocumentProxy.deleteBackward()
    }

    // MARK: - Диктовка

    private func collectReply() {
        guard let reply = mailbox?.takeReply() else { return }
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
                _ = session.handle(.reply(.failure(Self.L("keyboard.needsFullAccess"))))
            }
        case .sendStop:
            KeyboardChannel.post(KeyboardChannel.stopName)
        case .cancelRequest:
            mailbox?.cancelRequest()
        case .insert(let text):
            textDocumentProxy.insertText(text)
        case nil:
            break
        }
        if session.state != before { restartTimeout() }
        show()
    }

    private func restartTimeout() {
        timeout?.cancel()
        guard let limit = session.timeout else { return }
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(limit))
            guard !Task.isCancelled else { return }
            self?.handle(.timedOut)
        }
    }

    private func show() {
        let recording = session.state == .recording
        micButton.configuration?.title = recording ? Self.L("keyboard.stop") : Self.L("keyboard.dictate")
        micButton.configuration?.image = UIImage(systemName: recording ? "stop.fill" : "mic.fill")
        micButton.isEnabled = session.state == .idle || recording
        statusLabel.text = text(for: session.message)
    }

    private func text(for message: KeyboardSession.Message) -> String {
        switch message {
        case .none: return ""
        case .starting: return Self.L("keyboard.starting")
        case .recording: return Self.L("keyboard.recording")
        case .transcribing: return Self.L("keyboard.transcribing")
        case .inserted: return Self.L("keyboard.inserted")
        case .notResponding: return Self.L("keyboard.notResponding")
        case .noText: return Self.L("keyboard.noText")
        case .failed(let reason): return reason
        }
    }

    // MARK: - UI

    private lazy var micButton: UIButton = {
        var config = UIButton.Configuration.filled()
        config.title = Self.L("keyboard.dictate")
        config.image = UIImage(systemName: "mic.fill")
        config.imagePadding = 8
        config.cornerStyle = .large
        let button = UIButton(configuration: config)
        button.addTarget(self, action: #selector(tapMicrophone), for: .touchUpInside)
        return button
    }()

    private func buildUI() {
        view.backgroundColor = .secondarySystemBackground

        var nextConfig = UIButton.Configuration.gray()
        nextConfig.image = UIImage(systemName: "globe")
        let next = UIButton(configuration: nextConfig)
        next.addTarget(self, action: #selector(tapNextKeyboard), for: .touchUpInside)

        var deleteConfig = UIButton.Configuration.gray()
        deleteConfig.image = UIImage(systemName: "delete.left")
        let delete = UIButton(configuration: deleteConfig)
        delete.addTarget(self, action: #selector(tapDelete), for: .touchUpInside)

        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0

        let row = UIStackView(arrangedSubviews: [next, micButton, delete])
        row.spacing = 10
        row.distribution = .fill
        micButton.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [row, statusLabel])
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
            view.heightAnchor.constraint(equalToConstant: 180)
        ])
    }

    /// Свой минимальный L(): ядро приложения расширению недоступно,
    /// а строк здесь немного.
    private static func L(_ key: String) -> String {
        NSLocalizedString(key, bundle: Bundle(for: KeyboardViewController.self), comment: "")
    }
}
