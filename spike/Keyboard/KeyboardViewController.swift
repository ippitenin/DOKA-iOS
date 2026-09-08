import UIKit

/// Спайк клавиатуры: проверяем четыре гипотезы канала до основного приложения.
/// H1 — клавиатура умеет разбудить приложение через openURL (обход responder chain).
/// H2 — Darwin-сигнал доходит до приложения, живущего в фоне (без переключения экрана).
/// H3 — Darwin-сигнал доходит обратно, до живой клавиатуры.
/// H4 — чтение UIPasteboard из расширения: со системным баннером «Вставить» или без.
final class KeyboardViewController: UIInputViewController {

    private let status = UILabel()
    private var lines: [String] = []
    private var baselineKey: String { "pasteboard.baseline" }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()

        DarwinChannel.observe(DarwinChannel.dictationDone) { [weak self] in
            self?.log("📨 Darwin «готово» пойман живой клавиатурой")
            self?.insertFromPasteboard(reason: "Darwin")
        }
        log("клавиатура загружена")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Фолбэк: расширение могло быть выгружено, пока пользователь диктовал.
        // Тогда Darwin-сигнал ловить было некому — сверяем счётчик буфера.
        checkPasteboardChanged()
    }

    // MARK: - Действия

    @objc private func tapDictateViaURL() {
        rememberBaseline()
        let url = URL(string: "dokaspike://dictate?req=\(UUID().uuidString)")!
        let opened = openHostApp(url)
        log(opened ? "🚀 openURL ушёл" : "⛔️ openURL не нашёл UIApplication")
    }

    @objc private func tapDictateViaDarwin() {
        rememberBaseline()
        DarwinChannel.post(DarwinChannel.keyboardRequest)
        log("📤 Darwin-запрос отправлен (приложение должно быть в фоне)")
    }

    @objc private func tapPaste() {
        insertFromPasteboard(reason: "кнопка")
    }

    @objc private func tapNextKeyboard() {
        advanceToNextInputMode()
    }

    // MARK: - Буфер

    private func rememberBaseline() {
        let count = UIPasteboard.general.changeCount
        UserDefaults.standard.set(count, forKey: baselineKey)
        log("зафиксировал changeCount = \(count)")
    }

    private func checkPasteboardChanged() {
        let baseline = UserDefaults.standard.integer(forKey: baselineKey)
        let now = UIPasteboard.general.changeCount
        guard baseline != 0, now != baseline else { return }
        log("🔎 буфер изменился: \(baseline) → \(now)")
        insertFromPasteboard(reason: "changeCount")
    }

    /// Буфер отдаётся другому процессу не мгновенно: Darwin-сигнал прилетает
    /// раньше, чем система синхронизирует содержимое. Поэтому читаем с повторами.
    private func insertFromPasteboard(reason: String, attempt: Int = 0) {
        if let text = UIPasteboard.general.string, !text.isEmpty {
            textDocumentProxy.insertText(text)
            UserDefaults.standard.set(UIPasteboard.general.changeCount, forKey: baselineKey)
            let waited = Int(Double(attempt) * 120)
            log("✅ вставил (\(reason), ждал \(waited) мс): «\(text.prefix(30))…»")
            return
        }
        guard attempt < 12 else {
            log("⛔️ буфер не отдал текст за 1.4 с — повод: \(reason)")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.insertFromPasteboard(reason: reason, attempt: attempt + 1)
        }
    }

    // MARK: - Пробуждение приложения

    /// `UIApplication.shared` в расширении недоступен, а `extensionContext.open`
    /// для клавиатур не работает. Остаётся обход по цепочке ответчиков.
    private func openHostApp(_ url: URL) -> Bool {
        var responder: UIResponder? = self
        let selector = NSSelectorFromString("openURL:")
        while let current = responder {
            if current.responds(to: selector), !(current is KeyboardViewController) {
                current.perform(selector, with: url)
                return true
            }
            responder = current.next
        }
        return false
    }

    // MARK: - UI

    private func buildUI() {
        view.backgroundColor = UIColor.secondarySystemBackground

        let dictateURL = makeButton("🎤 Диктовать (URL)", #selector(tapDictateViaURL))
        let dictateDarwin = makeButton("📡 Диктовать (Darwin)", #selector(tapDictateViaDarwin))
        let paste = makeButton("📋 Вставить", #selector(tapPaste))
        let next = makeButton("🌐", #selector(tapNextKeyboard))

        status.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
        status.numberOfLines = 6
        status.textColor = .secondaryLabel

        let row = UIStackView(arrangedSubviews: [dictateURL, dictateDarwin])
        row.spacing = 8
        row.distribution = .fillEqually
        let row2 = UIStackView(arrangedSubviews: [paste, next])
        row2.spacing = 8

        let stack = UIStackView(arrangedSubviews: [row, row2, status])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            view.heightAnchor.constraint(equalToConstant: 260)
        ])
    }

    private func makeButton(_ title: String, _ action: Selector) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.cornerStyle = .medium
        let button = UIButton(configuration: config)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func log(_ text: String) {
        lines.append(text)
        if lines.count > 6 { lines.removeFirst(lines.count - 6) }
        status.text = lines.joined(separator: "\n")
        NSLog("[DOKASpike.keyboard] %@", text)
    }
}
