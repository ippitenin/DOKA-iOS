import UIKit

/// Время, которое iOS даёт свёрнутому приложению доделать начатое. Не отдать
/// его вовремя нельзя: тогда система не усыпляет приложение, а завершает.
@MainActor
final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(_ name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
