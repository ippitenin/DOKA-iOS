import SwiftUI
import XCTest
@testable import DOKA

/// Что клавиатура показывает на экране и почему раньше пропадала волна.
@MainActor
final class KeyboardViewTests: XCTestCase {
    /// Порядок уведомлений снят с iPhone 15 Pro: «ушли в фон», потом сразу
    /// «снова активны», без «вернулись из фона».
    func testMissedForegroundIsAnnounced() {
        let center = NotificationCenter()
        let repair = MissedForeground(center: center)
        var returns = 0
        let observer = center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in returns += 1 }
        defer { center.removeObserver(observer) }

        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertEqual(returns, 0, "в фон не уходили, говорить не о чем")

        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertTrue(repair.isBehind)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertEqual(returns, 1)
        repair.catchUp()
        XCTAssertEqual(returns, 1, "второй раз говорить незачем")

        // iOS сказала сама, повторять за ней не нужно.
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertEqual(returns, 2)
    }

    /// Числа измерены рядом с системной клавиатурой, см. `KeyboardTests`.
    func testHeightFollowsScreenAndSystem() {
        for (screen, old, new) in [(CGSize(width: 393, height: 852), 243.0, 236.0), (CGSize(width: 402, height: 874), 243, 236),
                                   (CGSize(width: 390, height: 844), 243, 236), (CGSize(width: 440, height: 956), 253, 255),
                                   (CGSize(width: 414, height: 896), 253, 255), (CGSize(width: 375, height: 812), 252, 245),
                                   (CGSize(width: 375, height: 667), 243, 243)] {
            XCTAssertEqual(KeyboardHeight.fitting(screen: screen, system: 26), old, "\(screen), iOS 26")
            XCTAssertEqual(KeyboardHeight.fitting(screen: screen, system: 27), new, "\(screen), iOS 27")
            XCTAssertGreaterThanOrEqual(min(old, new), KeyboardHeight.least)
        }
    }

    /// Клавиатура в одном процессе создаётся заново при каждом показе. Сигнал
    /// должна получить только последняя и только один раз.
    func testSignalFiresOnceHoweverManyTimesObserved() async throws {
        let name = "com.pitenin.doka.test.\(UUID().uuidString)"
        var heard: [Int] = []
        for keyboard in 1...3 { KeyboardChannel.observe(name) { heard.append(keyboard) } }
        KeyboardChannel.post(name)
        let deadline = Date().addingTimeInterval(5)
        while heard.isEmpty, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        // Лишние срабатывания пришли бы следом.
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(heard, [3])
    }

    /// Шейдеры могут не нарисоваться, а капелька на записи видна всегда.
    func testDropIsVisibleWithoutShaders() throws {
        for (width, pulse) in [(173.0, nil), (60.0, 0.5)] as [(Double, Double?)] {
            let drop = PlainDrop(size: CGSize(width: width, height: 60), level: 0.5, pulse: pulse)
            let image = try XCTUnwrap(ImageRenderer(content: drop).cgImage)
            var pixel = [UInt8](repeating: 0, count: 4)
            let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: -image.width / 2, y: -image.height / 2, width: image.width, height: image.height))
            XCTAssertEqual(pixel[3], 255, "середина прозрачная")
            XCTAssertGreaterThan(pixel[0], 120, "голоса не видно")
        }
    }
}
