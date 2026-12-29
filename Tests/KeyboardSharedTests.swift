import XCTest
@testable import DOKA

final class KeyboardSharedTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("level-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    /// Два отображения одного файла, как у приложения и клавиатуры.
    func testLevelIsSeenThroughSharedMemory() throws {
        let app = try XCTUnwrap(KeyboardLevel(folder: folder))
        let keyboard = try XCTUnwrap(KeyboardLevel(folder: folder))
        XCTAssertEqual(keyboard.value, 0)
        app.value = 0.75
        XCTAssertEqual(keyboard.value, 0.75)
        app.value = 7
        XCTAssertEqual(keyboard.value, 1)
        app.value = .nan
        XCTAssertEqual(keyboard.value, 0)
    }

    /// Кнопка «Включить DOKA»: срок вышел или DOKA смолчала, хотя срок идёт.
    /// Дежурство началось заново, срок другой, и клавиатура снова готова.
    func testSilentStandbyIsAsleepUntilItRestarts() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let shared = KeyboardShared(defaults: defaults)
        XCTAssertFalse(shared.isAwake(silent: nil))
        shared.standbyUntil = Date().addingTimeInterval(60)
        XCTAssertTrue(shared.isAwake(silent: nil))
        XCTAssertFalse(shared.isAwake(silent: shared.standbyUntil))
        let silent = shared.standbyUntil
        shared.standbyUntil = Date().addingTimeInterval(120)
        XCTAssertTrue(shared.isAwake(silent: silent))
    }

    func testPastStandbyDoesNotCount() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let shared = KeyboardShared(defaults: defaults)
        XCTAssertNil(shared.standbyUntil)
        shared.standbyUntil = Date().addingTimeInterval(-1)
        XCTAssertNil(shared.standbyUntil)
        shared.standbyUntil = Date().addingTimeInterval(60)
        XCTAssertNotNil(shared.standbyUntil)
        XCTAssertTrue(shared.haptics)
        shared.lastText = ""
        XCTAssertNil(shared.lastText)
    }

    func testSpaceBetweenDictations() {
        XCTAssertEqual(KeyboardText.joined("Привет", after: nil), "Привет")
        XCTAssertEqual(KeyboardText.joined("Привет", after: ""), "Привет")
        XCTAssertEqual(KeyboardText.joined("Привет", after: "Да."), " Привет")
        XCTAssertEqual(KeyboardText.joined("привет", after: "ну"), " привет")
        XCTAssertEqual(KeyboardText.joined("Привет", after: "Да. "), "Привет")
        XCTAssertEqual(KeyboardText.joined("Привет", after: "строка\n"), "Привет")
        XCTAssertEqual(KeyboardText.joined("Привет", after: "«"), "Привет")
        XCTAssertEqual(KeyboardText.joined(", и ещё", after: "да"), ", и ещё")
        XCTAssertEqual(KeyboardText.joined("«Да»", after: "сказал"), " «Да»")
    }

    /// Текст уже вставили из буфера обмена, второй раз он не нужен.
    func testFindsTextAlreadyInField() {
        XCTAssertTrue(KeyboardText.ends("Привет! Перенеси встречу. ", with: "Перенеси встречу."))
        XCTAssertFalse(KeyboardText.ends("Привет!", with: "Перенеси встречу."))
        XCTAssertFalse(KeyboardText.ends(nil, with: "Привет"))
        XCTAssertFalse(KeyboardText.ends("", with: "Привет"))
        XCTAssertFalse(KeyboardText.ends("Да", with: "Конечно, да. Да"), "случайное совпадение конца не повтор")
        let long = String(repeating: "слово ", count: 30) + "конец"
        XCTAssertTrue(KeyboardText.ends(String(long.suffix(60)), with: long), "поле отдаёт только хвост")
    }

    // MARK: - Убрать вставленное

    private let field = UUID()
    private func insertion(_ text: String, context: String?) -> KeyboardInsertion {
        KeyboardInsertion(text: text, document: field, context: context)
    }

    func testInsertionStaysWhileNothingChanges() {
        var inserted = insertion("Встречу перенесли.", context: "Привет! Встречу перенесли.")
        XCTAssertTrue(inserted.isStillThere(document: field, context: "Привет! Встречу перенесли."))
    }

    /// Поле узнаёт о вставке с опозданием, а длинную показывает не целиком.
    func testInsertionWaitsForTheField() {
        var late = insertion("Да.", context: nil)
        XCTAssertTrue(late.isStillThere(document: field, context: "Да."))
        var long = insertion("Первая фраза. Вторая фраза.", context: "Вторая фраза.")
        XCTAssertTrue(long.isStillThere(document: field, context: "Вторая фраза."))
    }

    /// Сигнал о смене курсора приходит раньше, чем поле покажет вставку.
    func testStaleFieldDoesNotForgetInsertion() {
        var inserted = insertion("Да.", context: "Привет! ")
        XCTAssertFalse(inserted.isGone(document: field, context: "Привет! "))
        XCTAssertFalse(inserted.isGone(document: field, context: "Привет! Да."))
        XCTAssertTrue(inserted.isGone(document: field, context: "Привет! Да. И"))
        XCTAssertTrue(inserted.isGone(document: UUID(), context: "Привет! Да."))
    }

    func testInsertionIsGoneAfterTyping() {
        var inserted = insertion("Да.", context: "Да.")
        XCTAssertFalse(inserted.isStillThere(document: field, context: "Да. И"))
        XCTAssertFalse(inserted.isStillThere(document: field, context: ""))
    }

    /// В другом поле тоже «Да.», стирать его нельзя.
    func testInsertionBelongsToItsField() {
        var inserted = insertion("Встречу перенесли. Да.", context: "Встречу перенесли. Да.")
        XCTAssertFalse(inserted.isStillThere(document: UUID(), context: "Да."))
        XCTAssertFalse(inserted.isStillThere(document: field, context: "Да."))
    }
}
