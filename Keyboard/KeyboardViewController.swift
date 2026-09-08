import UIKit

/// Клавиатура DOKA. Намеренно тонкая: ни записи, ни распознавания здесь нет
/// и быть не может — расширению запрещён микрофон, а лимит памяти у него
/// в десятки мегабайт. Вся работа идёт в приложении, сюда приходит готовый текст.
final class KeyboardViewController: UIInputViewController {

    private let statusLabel = UILabel()
    private var isRecording = false
    private var lastInsertedChangeCount = -1

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()

        KeyboardChannel.observe(KeyboardChannel.doneName) { [weak self] in
            self?.setRecording(false)
            self?.insertResult(attempt: 0)
        }
        KeyboardChannel.observe(KeyboardChannel.failedName) { [weak self] in
            self?.setRecording(false)
            self?.status(Self.L("keyboard.failed"))
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Запасной путь: расширение могло быть выгружено, пока шла диктовка,
        // и сигнал ловить было некому. Тогда о готовности говорит буфер.
        insertResult(attempt: 0, silentIfEmpty: true)
    }

    // MARK: - Действия

    @objc private func tapMicrophone() {
        if isRecording {
            KeyboardChannel.post(KeyboardChannel.stopName)
            status(Self.L("keyboard.transcribing"))
        } else {
            lastInsertedChangeCount = UIPasteboard.general.changeCount
            KeyboardChannel.post(KeyboardChannel.requestName)
            setRecording(true)
        }
    }

    @objc private func tapNextKeyboard() {
        advanceToNextInputMode()
    }

    @objc private func tapDelete() {
        textDocumentProxy.deleteBackward()
    }

    // MARK: - Вставка

    /// Буфер отдаётся другому процессу не мгновенно — читаем с повторами.
    /// Дедупликация по номеру изменения: сигнал и запасная проверка могут
    /// сработать оба, и без неё текст вставляется дважды.
    private func insertResult(attempt: Int, silentIfEmpty: Bool = false) {
        let changeCount = UIPasteboard.general.changeCount
        if changeCount != lastInsertedChangeCount,
           let text = UIPasteboard.general.string, !text.isEmpty {
            lastInsertedChangeCount = changeCount
            textDocumentProxy.insertText(text)
            status(Self.L("keyboard.inserted"))
            return
        }
        guard attempt < KeyboardChannel.pasteboardPollAttempts else {
            if !silentIfEmpty { status(Self.L("keyboard.noResult")) }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + KeyboardChannel.pasteboardPollInterval) { [weak self] in
            self?.insertResult(attempt: attempt + 1, silentIfEmpty: silentIfEmpty)
        }
    }

    // MARK: - UI

    private func setRecording(_ recording: Bool) {
        isRecording = recording
        micButton.configuration?.title = recording ? Self.L("keyboard.stop") : Self.L("keyboard.dictate")
        micButton.configuration?.image = UIImage(systemName: recording ? "stop.fill" : "mic.fill")
        status(recording ? Self.L("keyboard.recording") : "")
    }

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

    private func status(_ text: String) {
        statusLabel.text = text
    }

    /// Свой минимальный L(): ядро приложения расширению недоступно,
    /// а строк здесь пять штук.
    private static func L(_ key: String) -> String {
        NSLocalizedString(key, bundle: Bundle(for: KeyboardViewController.self), comment: "")
    }
}
