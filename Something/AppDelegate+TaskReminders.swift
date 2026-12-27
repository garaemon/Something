import Foundation

// The Org tasks: their rows in the launcher and their notifications.
extension AppDelegate {
    /// Keeps the reminders in step with the org directory of the settings, and
    /// scans it from now on.
    func startTaskReminders(center: ReminderNotificationCenter, catalog: OrgTaskCatalog) {
        let monitor = TaskReminderMonitor(
            catalog: catalog,
            scheduler: TaskReminderScheduler(center: center),
            readOrgDirectoryPath: { [weak self] in self?.settings.orgDirectoryPath ?? "" }
        )
        monitor.onTasksLoaded = { [weak self] tasks in
            self?.launcherViewModel?.replaceSource(Self.makeTaskSource(tasks))
        }
        taskReminderMonitor = monitor
        monitor.start()
    }

    static func makeTaskSource(_ tasks: [OrgTask]) -> TaskSource {
        TaskSource(
            tasks: tasks,
            now: Date(),
            calendar: .current,
            openTask: { OrgTaskOpener.openTask(at: $0.location) }
        )
    }
}
