import XCTest
@testable import DOKA

/// Чистая логика вокруг tinyasr: ответ библиотеки → текст, выбор языка,
/// подъём громкости. Числа порогов сняты замером 29.12.2026.
final class TinyASRTextTests: XCTestCase {

    // MARK: - Текст

    func testJoinsWordsWithSpaces() {
        let json = #"[{"text":"Привет,","start":0.1,"end":0.4},{"text":"мир.","start":0.5,"end":0.9}]"#
        XCTAssertEqual(TinyASRText.text(fromPiece: json), "Привет, мир.")
    }

    func testJoinFlagGluesWordToPrevious() {
        let json = #"[{"text":"а","start":0,"end":0},{"text":"б","start":0,"end":0,"join":true}]"#
        XCTAssertEqual(TinyASRText.text(fromPiece: json), "аб")
    }

    func testEmptyOrBrokenPieceGivesEmptyText() {
        XCTAssertEqual(TinyASRText.text(fromPiece: "[]"), "")
        XCTAssertEqual(TinyASRText.text(fromPiece: "не json"), "")
    }

    // MARK: - Язык

    func testSupportedLanguagesPassThrough() {
        XCTAssertEqual(TinyASRLanguage.choice(for: "ru"), .fixed("ru"))
        XCTAssertEqual(TinyASRLanguage.choice(for: "en"), .fixed("en"))
        XCTAssertEqual(TinyASRLanguage.choice(for: "uk"), .fixed("uk"))
    }

    func testMissingLanguageMeansDetection() {
        XCTAssertEqual(TinyASRLanguage.choice(for: nil), .detect)
        XCTAssertEqual(TinyASRLanguage.choice(for: "auto"), .detect)
    }

    func testForeignLanguageIsRejected() {
        XCTAssertEqual(TinyASRLanguage.choice(for: "de"), .unsupported)
    }

    func testDetectionFallsBackToRussianWhenUnsure() {
        // Русские короткие фразы определитель принимал за украинские
        // с уверенностью до 0,91, за английские — до 0,14.
        XCTAssertEqual(TinyASRLanguage.resolve(detected: "uk", probability: 0.91), "ru")
        XCTAssertEqual(TinyASRLanguage.resolve(detected: "en", probability: 0.14), "ru")
        XCTAssertEqual(TinyASRLanguage.resolve(detected: nil, probability: 0), "ru")
    }

    func testConfidentDetectionIsTrusted() {
        XCTAssertEqual(TinyASRLanguage.resolve(detected: "en", probability: 0.45), "en")
        XCTAssertEqual(TinyASRLanguage.resolve(detected: "uk", probability: 0.96), "uk")
        XCTAssertEqual(TinyASRLanguage.resolve(detected: "ru", probability: 0.2), "ru")
    }

    // MARK: - Громкость

    private func tone(db: Float, seconds: Double = 1) -> [Float] {
        let amplitude = pow(10, db / 20) * Float(2).squareRoot()
        return (0..<Int(seconds * 16_000)).map { amplitude * sin(Float($0) * 0.2) }
    }

    func testWhisperIsRaisedToTarget() {
        let raised = TinyASRGain.apply(to: tone(db: -43))
        XCTAssertEqual(TinyASRGain.level(of: raised), -20, accuracy: 0.5)
    }

    func testNormalSpeechIsUntouched() {
        let speech = tone(db: -30)
        XCTAssertEqual(TinyASRGain.apply(to: speech), speech)
    }

    func testNearSilenceIsUntouched() {
        // Поднимать нечего: громче станет только шум комнаты.
        let silence = tone(db: -75)
        XCTAssertEqual(TinyASRGain.apply(to: silence), silence)
        XCTAssertEqual(TinyASRGain.apply(to: []), [])
    }

    func testRaisedSamplesStayInRange() {
        var samples = tone(db: -45)
        samples[8_000] = 0.9   // щелчок поверх шёпота
        XCTAssertTrue(TinyASRGain.apply(to: samples).allSatisfy { abs($0) <= 1 })
    }
}
