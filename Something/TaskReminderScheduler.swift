import Foundation
import os

/// The part of the notification center that the reminders use.
struct ReminderNotificationCenter {
    /// Returns the identifiers of the notifications that wait for their time.
    let loadPendingIDs: () async -> [String]
    /// Asks the user for the permission on the first call, and returns whether
    /// it is granted.
    let requestAuthorization: () async -> Bool
    let add: (TaskReminder) async throws -> Void
    let removePending: ([String]) -> Void
}

/// Keeps the pending notifications equal to the reminders of the last scan, so
/// that a task that was done or rescheduled in Emacs loses its old reminder.
@MainActor
final class TaskReminderScheduler {
    private static let logger = Logger(subsystem: AppLog.subsystem, category: "reminder")

    private let center: ReminderNotificationCenter
    private var lastSync: Task<Void, Never>?

    init(center: ReminderNotificationCenter) {
        self.center = center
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
        let missingReminders = reminders.filter { !pendingIDs.contains($0.id) }
        // The permission prompt waits for the first reminder, so that a user
        // without scheduled tasks never sees it.
        guard !missingReminders.isEmpty else { return }
        guard await center.requestAuthorization() else {
            Self.logger.error("Notifications are not allowed, so no task reminder is set")
            return
        }
        for reminder in missingReminders {
            do {
                try await center.add(reminder)
            } catch {
                Self.logger.error("Could not set a reminder: \(error.localizedDescription)")
            }
        }
    }
}
