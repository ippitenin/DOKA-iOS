import UIKit

/// Возвращение из фона, о котором iOS забыла сказать.
///
/// ЛОВУШКА: процесс клавиатуры переживает уход из приложения и возвращение. О
/// том, что ушли в фон, iOS ему сообщает, а потом присылает только «снова
/// активны» без «вернулись из фона» (iPhone 15 Pro, iOS 27.2.1, 30.12.2026).
/// Модуль, который рисует шейдеры SwiftUI, ждёт именно второго и до конца жизни
/// процесса не рисует ничего: вместо капельки оставалось пятно свечения.
@MainActor
final class MissedForeground {
    static let shared = MissedForeground()

    private let center: NotificationCenter
    private(set) var isBehind = false
    private var observers: [NSObjectProtocol] = []

    init(center: NotificationCenter = .default) {
        self.center = center
        observe(UIApplication.didEnterBackgroundNotification) { $0.isBehind = true }
        observe(UIApplication.willEnterForegroundNotification) { $0.isBehind = false }
        observe(UIApplication.didBecomeActiveNotification) { $0.catchUp() }
    }

    deinit { observers.forEach(center.removeObserver) }

    /// Договаривает за iOS, если она промолчала. Звать, только когда вид на экране.
    func catchUp() {
        guard isBehind else { return }
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    private func observe(_ name: Notification.Name, _ handler: @escaping @MainActor (MissedForeground) -> Void) {
        observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { if let self { handler(self) } }
        })
    }
}
