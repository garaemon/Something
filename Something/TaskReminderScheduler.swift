import Foundation
import os

/// The part of the notification center that the reminders use.
struct ReminderNotificationCenter {
    /// Returns the identifiers of the notifications that wait for their time.
    let loadPendingIDs: () async -> [String]
    /// Asks the user for the permission on the first call, and returns whether
    /// it is granted.
    let requestAuthorization: () async throws -> Bool
    /// Requests the notification of a reminder, which shows at once when its
    /// time has passed.
    let add: (TaskReminder) async throws -> Void
    let removePending: ([String]) -> Void
    /// Tells the user that a reminder cannot show without the permission.
    let reportMissingPermission: @MainActor () -> Void
}

/// Keeps the pending notifications equal to the reminders of the last scan, so
/// that a task that was done or rescheduled in Emacs loses its old reminder.
@MainActor
final class TaskReminderScheduler {
    private static let logger = Logger(subsystem: AppLog.subsystem, category: "reminder")

    private let center: ReminderNotificationCenter
    private let now: () -> Date
    private var lastSync: Task<Void, Never>?
    // A reminder leaves the pending ones when it shows, so that an older scan
    // that still lists it would show it again.
    private var requestedIDs: Set<String> = []
    private var hasReportedMissingPermission = false

    init(center: ReminderNotificationCenter, now: @escaping () -> Date = Date.init) {
        self.center = center
        self.now = now
    }

    /// Requests the missing reminders and removes the outdated ones. Syncs run
    /// one after another, so that an older one never undoes a newer one.
    @discardableResult
    func sync(_ reminders: [TaskReminder]) -> Task<Void, Never> {
        let previousSync = lastSync
        let sync = Task {
            await previousSync?.value
            await self.apply(reminders)
        }
        lastSync = sync
        return sync
    }

    private func apply(_ reminders: [TaskReminder]) async {
        let pendingIDs = Set(
            await center.loadPendingIDs().filter { $0.hasPrefix(TaskReminder.identifierPrefix) }
        )
        let outdatedIDs = pendingIDs.subtracting(reminders.map(\.id))
        if !outdatedIDs.isEmpty { center.removePending(outdatedIDs.sorted()) }
        let missingReminders = reminders.filter { reminder in
            let hasShown = requestedIDs.contains(reminder.id) && reminder.date <= now()
            return !pendingIDs.contains(reminder.id) && !hasShown
        }
        // The permission prompt waits for the first reminder, so that a user
        // without scheduled tasks never sees it.
        guard !missingReminders.isEmpty else { return }
        guard await isAuthorized() else {
            // The scan repeats every few minutes, so one report has to do.
            if !hasReportedMissingPermission { center.reportMissingPermission() }
            hasReportedMissingPermission = true
            return
        }
        for reminder in missingReminders {
            do {
                // The user may have answered the prompt after the time of the
                // reminder, which then shows late instead of never.
                try await center.add(reminder)
                requestedIDs.insert(reminder.id)
                Self.logger.notice("Set a reminder for \(reminder.date, privacy: .public)")
            } catch {
                Self.logger.error("Could not set a reminder: \(error, privacy: .public)")
            }
        }
    }

    private func isAuthorized() async -> Bool {
        // The call returns only once the user answers the prompt.
        Self.logger.notice("Asking for the permission to show notifications")
        do {
            if try await center.requestAuthorization() { return true }
            Self.logger.error("The user does not allow notifications, so no reminder is set")
        } catch {
            Self.logger.error("macOS refused notifications: \(error, privacy: .public)")
        }
        return false
    }
}
