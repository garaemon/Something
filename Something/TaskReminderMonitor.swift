import Foundation

/// Scans the org directory again and again, and keeps the reminders in step
/// with its tasks. Org stays the only place that holds the tasks.
@MainActor
final class TaskReminderMonitor {
    /// The time between two scans. A change in Emacs reaches the reminders
    /// within this time.
    nonisolated static let scanInterval: TimeInterval = 300

    /// The tasks of the last finished scan.
    var tasks: [OrgTask] { loader.cachedItems }
    /// Receives the tasks of each scan, done ones included.
    var onTasksLoaded: ([OrgTask]) -> Void = { _ in }

    private let loader: BackgroundListLoader<String, OrgTask>
    private var timer: Timer?

    /// Creates a monitor of the org directory at the path that
    /// `readOrgDirectoryPath` returns at each scan.
    init(
        catalog: OrgTaskCatalog,
        scheduler: TaskReminderScheduler,
        readOrgDirectoryPath: @escaping () -> String,
        now: @escaping () -> Date = Date.init
    ) {
        loader = BackgroundListLoader(
            queueLabel: "com.garaemon.Something.taskList",
            readKey: readOrgDirectoryPath,
            makeLoadFunction: {
                { catalog.loadTasks(URL(fileURLWithPath: $0, isDirectory: true)) }
            }
        )
        loader.onItemsLoaded = { [weak self] tasks in
            self?.onTasksLoaded(tasks)
            scheduler.sync(TaskReminderPlanner.makeReminders(for: tasks, now: now()))
        }
    }

    /// Scans now, and then every `interval` seconds until the monitor goes away.
    func start(interval: TimeInterval = TaskReminderMonitor.scanInterval) {
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(
            withTimeInterval: interval,
            repeats: true,
            block: { [weak self] timer in
                MainActor.assumeIsolated {
                    guard let self else {
                        timer.invalidate()
                        return
                    }
                    self.refresh()
                }
            }
        )
    }

    /// Scans now, unless a scan is running.
    func refresh() {
        loader.refresh()
    }

    /// Scans after the org files changed, also when a scan is running, because
    /// that one may have read the files before the change.
    func refreshAfterChange() {
        loader.refreshAfterChange()
    }
}
