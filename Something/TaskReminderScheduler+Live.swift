import Foundation
import UserNotifications

// The real notification center. Tests must not run this file, because it asks
// for a permission and leaves notifications behind.
extension ReminderNotificationCenter {
    static func makeLive() -> ReminderNotificationCenter {
        let center = UNUserNotificationCenter.current()
        // The center holds its delegate weakly.
        center.delegate = ReminderBannerPresenter.shared
        return ReminderNotificationCenter(
            loadPendingIDs: { await center.pendingNotificationRequests().map(\.identifier) },
            requestAuthorization: {
                (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            },
            add: { try await center.add(makeRequest(for: $0)) },
            removePending: { center.removePendingNotificationRequests(withIdentifiers: $0) }
        )
    }

    private static func makeRequest(for reminder: TaskReminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = "Scheduled for \(reminder.date.formatted(date: .omitted, time: .shortened))"
        content.sound = .default
        // Components without a time zone keep 09:00 at 09:00 after a trip, as
        // Org does.
        let components = Calendar(identifier: .gregorian)
            .dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
        return UNNotificationRequest(
            identifier: reminder.id,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
    }
}

/// Shows the banner of a reminder while the launcher is in front. macOS
/// otherwise drops the banner of the active application.
private final class ReminderBannerPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderBannerPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
