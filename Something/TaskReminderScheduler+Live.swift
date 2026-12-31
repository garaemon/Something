import AppKit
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
                try await center.requestAuthorization(options: [.alert, .sound])
            },
            add: { try await center.add(makeRequest(for: $0)) },
            removePending: { center.removePendingNotificationRequests(withIdentifiers: $0) },
            reportMissingPermission: {
                // A modal alert inside a main actor task would stop the main
                // queue, and with it the launcher, until the user answers.
                RunLoop.main.perform { MainActor.assumeIsolated { showMissingPermissionAlert() } }
            }
        )
    }

    private static let alertSuppressionKey = "suppressesMissingNotificationPermissionAlert"

    // macOS asks for the permission only once, and a refused reminder would
    // otherwise be missing without a sign.
    @MainActor
    private static func showMissingPermissionAlert() {
        guard !UserDefaults.standard.bool(forKey: alertSuppressionKey) else { return }
        let alert = NSAlert()
        alert.messageText = "Task reminders are off"
        alert.informativeText =
            "Your tasks are saved, but macOS does not allow Something to show notifications. "
            + "Allow them in System Settings to be reminded at the scheduled time."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Not Now")
        alert.showsSuppressionButton = true
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if alert.suppressionButton?.state == .on {
            UserDefaults.standard.set(true, forKey: alertSuppressionKey)
        }
        if response == .alertFirstButtonReturn { openNotificationSettings() }
    }

    private static func openNotificationSettings() {
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? ""
        let settingsURL = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
                + "?id=\(bundleIdentifier)"
        )
        if let settingsURL { NSWorkspace.shared.open(settingsURL) }
    }

    private static func makeRequest(for reminder: TaskReminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = "Scheduled for \(reminder.date.formatted(date: .omitted, time: .shortened))"
        content.sound = .default
        return UNNotificationRequest(
            identifier: reminder.id,
            content: content,
            trigger: makeTrigger(at: reminder.date)
        )
    }

    // A calendar trigger in the past never fires, and no trigger shows the
    // notification at once.
    private static func makeTrigger(at date: Date) -> UNNotificationTrigger? {
        guard date > Date() else { return nil }
        // The components name their calendar, because the one of the user can
        // count other years, such as the Japanese calendar.
        let components = Calendar(identifier: .gregorian)
            .dateComponents([.calendar, .year, .month, .day, .hour, .minute], from: date)
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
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
