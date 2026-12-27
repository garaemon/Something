import Foundation

// The notifications at the scheduled time of the Org tasks.
extension AppDelegate {
    /// Keeps the reminders in step with the org directory of the settings, and
    /// scans it from now on.
    func startTaskReminders(center: ReminderNotificationCenter, catalog: OrgTaskCatalog) {
        let monitor = TaskReminderMonitor(
            catalog: catalog,
            scheduler: TaskReminderScheduler(center: center),
            readOrgDirectoryPath: { [weak self] in self?.settings.orgDirectoryPath ?? "" }
        )
        taskReminderMonitor = monitor
        monitor.start()
    }
}
