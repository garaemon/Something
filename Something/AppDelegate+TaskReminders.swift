import Foundation

// The Org tasks: their rows in the launcher and their notifications.
extension AppDelegate {
    /// Keeps the reminders in step with the org directory of the settings, and
    /// scans it from now on.
    func startTaskReminders(
        center: ReminderNotificationCenter,
        catalog: OrgTaskCatalog,
        checkEmacsServer: @escaping () -> Bool
    ) {
        let monitor = TaskReminderMonitor(
            catalog: catalog,
            scheduler: TaskReminderScheduler(center: center),
            checkEmacsServer: checkEmacsServer,
            readOrgDirectoryPath: { [weak self] in self?.settings.orgDirectoryPath ?? "" }
        )
        monitor.onScanned = { [weak self] scan in
            guard let self else { return }
            launcherViewModel?.replaceSource(makeTaskSource(scan))
        }
        taskReminderMonitor = monitor
        monitor.start()
    }

    func makeTaskSource(_ scan: OrgTaskScan) -> TaskSource {
        TaskSource(
            tasks: scan.tasks,
            now: Date(),
            calendar: .current,
            openTask: { OrgTaskOpener.openTask(at: $0.location) },
            changeTask: scan.isEmacsServerRunning
                ? { [weak self] change, task in self?.changeTask(change, task) } : nil
        )
    }

    // The next scan updates the reminders, which follow the tasks.
    private func changeTask(_ change: OrgTaskChange, _ task: OrgTask) {
        OrgTaskChanger.apply(
            change,
            to: task,
            onSaved: { [weak self] in self?.taskReminderMonitor?.refreshAfterChange() }
        )
    }
}
