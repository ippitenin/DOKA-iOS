import XCTest

/// Запуск с придуманными данными и нарисованной диктовкой (`App/Core/Demo.swift`):
/// настоящие записи и микрофон тесты не трогают.
@MainActor
enum DemoApp {
    /// iOS 26 сообщает рамку карточки по её содержимому, и вместе с ним она
    /// «меняет размер». С iOS 27 рамка настоящая.
    static var knowsCardFrames: Bool { if #available(iOS 27.0, *) { true } else { false } }

    /// Страницы справки, как их зовут кнопки `guide.…`.
    static let guideTopics = ["app", "keyboard", "actionButton", "control", "files", "dictionary", "trouble"]

    static func launch(data: String = "few", result: String? = nil, keyboard: String = "added",
                       language: String = "ru", environment: [String: String] = [:],
                       arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = environment.merging(["DOKA_DEMO_DATA": data, "DOKA_DEMO_KEYBOARD": keyboard]) { own, _ in own }
        if let result { app.launchEnvironment["DOKA_DEMO_RESULT"] = result }
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "ru" ? "ru_RU" : "en_US",
                               "-keepAlive", "NO"] + arguments
        app.launch()
        return app
    }
}

extension XCUIApplication {
    /// Элемент, докрутив до него экран: на маленьком телефоне и крупном шрифте
    /// нижние строки начинаются за краем.
    func reach(_ identifier: String) -> XCUIElement {
        for _ in 0..<6 where !element(identifier).exists || !element(identifier).isHittable { swipeUp(velocity: .slow) }
        return element(identifier)
    }

    func element(_ identifier: String) -> XCUIElement {
        descendants(matching: .any).matching(identifier: identifier).firstMatch
    }
}

extension XCUIElement {
    /// `waitForExistence` первый раз смотрит через секунду, даже если элемент
    /// уже на экране.
    func appears(within timeout: TimeInterval = 5) -> Bool { exists || waitForExistence(timeout: timeout) }

    func disappears(within timeout: TimeInterval = 5) -> Bool { !exists || waitForNonExistence(timeout: timeout) }
}

/// Места элементов до и после нажатия. Весь экран читается одним снимком:
/// поиск по одному элементу стоит больше секунды каждый.
@MainActor
struct Layout {
    private let frames: [String: CGRect]
    private let app: XCUIApplication

    init(_ identifiers: [String], in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        self.app = app
        if let first = identifiers.first { _ = app.element(first).appears() }
        frames = Self.frames(of: identifiers, in: app)
        for identifier in identifiers where frames[identifier] == nil {
            XCTFail("нет элемента \(identifier)", file: file, line: line)
        }
    }

    subscript(identifier: String) -> CGRect { frames[identifier] ?? .null }

    static func frames(of identifiers: [String], in app: XCUIApplication) -> [String: CGRect] {
        guard let root = try? app.snapshot() else { return [:] }
        var frames: [String: CGRect] = [:]
        var queue: [XCUIElementSnapshot] = [root]
        while let node = queue.popLast() {
            if identifiers.contains(node.identifier), frames[node.identifier] == nil { frames[node.identifier] = node.frame }
            queue += node.children
        }
        return frames
    }

    /// Ничего не сдвинулось и не изменило размер, допуск полпункта. Анимации
    /// даём дойти до конца, но не дольше секунды.
    func assertUnchanged(_ moment: String, file: StaticString = #filePath, line: UInt = #line) {
        var problems: [String] = []
        let deadline = Date().addingTimeInterval(1)
        repeat {
            let now = Self.frames(of: Array(frames.keys), in: app)
            problems = frames.compactMap { identifier, before in
                guard let after = now[identifier] else { return "пропал \(identifier)" }
                let shift = max(abs(after.minX - before.minX), abs(after.minY - before.minY),
                                abs(after.width - before.width), abs(after.height - before.height))
                return shift <= 0.5 ? nil : "\(identifier) съехал, было \(before), стало \(after)"
            }
        } while !problems.isEmpty && Date() < deadline
        for problem in problems { XCTFail("\(moment): \(problem)", file: file, line: line) }
    }
}
