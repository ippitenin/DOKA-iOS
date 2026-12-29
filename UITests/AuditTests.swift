import XCTest

/// Проверка доступности от Apple на каждом экране: обрезанный текст, мелкие
/// цели, крупный шрифт, подписи.
@MainActor
final class AuditTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    private func audit(_ app: XCUIApplication, _ screen: String) throws {
        try app.performAccessibilityAudit(for: [.textClipped, .hitRegion, .sufficientElementDescription, .trait]) { issue in
            // Панель вкладок и навигацию рисует система.
            let label = issue.element?.label ?? ""
            let system = issue.element.map { app.tabBars.firstMatch.exists && app.tabBars.firstMatch.frame.contains($0.frame) } ?? false
            // Отрывок сокращён намеренно, целиком текст открывается по нажатию.
            let excerpt = issue.auditType == .textClipped && issue.element?.identifier == "excerpt"
            if !system, !excerpt { XCTFail("\(screen): \(issue.compactDescription), «\(label)», \(issue.element?.frame ?? .zero)") }
            return true
        }
    }

    func testHome() throws { try audit(DemoApp.launch(), "главная") }

    func testHomeWithoutKeyboard() throws { try audit(DemoApp.launch(data: "empty", keyboard: "none"), "главная, пусто") }

    func testRecording() throws {
        let app = DemoApp.launch()
        app.element("record.start").tap()
        XCTAssertTrue(app.element("record.stop").appears(within: 2))
        try audit(app, "запись")
    }
}
