import AudioToolbox
import UIKit

/// Отдача под пальцем, одна на приложение и клавиатуру. Каждому событию своя,
/// и только значимому: переключатели, свайпы и меню система озвучивает сама.
///
/// ЛОВУШКА: пока включён микрофон, iOS глушит вибрацию приложения. Разрешает её
/// `AudioSessionController`, без этого на дежурстве отдачи нет совсем.
@MainActor
enum Haptics {
    enum Event {
        /// Запись пошла.
        case start
        /// Запись остановлена, дальше распознавание.
        case stop
        /// Текст готов, скопировано, сохранено.
        case success
        /// Отменено или удалено.
        case warning
        case error
        /// Очередной шаг выбора: столбик графика, отмеченная запись.
        case selection
        /// Клавиша клавиатуры DOKA.
        case key
    }

    /// Переключатель «Вибрация» в настройках.
    static var isEnabled = true

    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let notification = UINotificationFeedbackGenerator()
    private static let selection = UISelectionFeedbackGenerator()

    /// Будит мотор заранее, чтобы толчок совпал с нажатием.
    static func prepare() {
        guard isEnabled else { return }
        medium.prepare()
    }

    static func play(_ event: Event) {
        guard isEnabled else { return }
        switch event {
        case .start: medium.impactOccurred()
        case .stop: light.impactOccurred()
        case .success: notification.notificationOccurred(.success)
        case .warning: notification.notificationOccurred(.warning)
        case .error: notification.notificationOccurred(.error)
        case .selection: selection.selectionChanged()
        case .key: light.impactOccurred(intensity: 0.7)
        }
    }

    /// Генераторы отдачи в фоне молчат, а команда «Диктовать» чаще всего
    /// приходит туда. Системные толчки слышны и там: 1519 короткий, 1520
    /// сильный, 1521 тройной.
    static func playInBackground(_ event: Event) {
        guard isEnabled else { return }
        switch event {
        case .start, .stop, .selection, .key: AudioServicesPlaySystemSound(1519)
        case .success: AudioServicesPlaySystemSound(1520)
        case .warning, .error: AudioServicesPlaySystemSound(1521)
        }
    }
}
