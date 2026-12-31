import Foundation

/// What one scan found.
struct OrgTaskScan {
    static let empty = OrgTaskScan(tasks: [], isEmacsServerRunning: false)

    /// The tasks of the org directory, done ones included.
    let tasks: [OrgTask]
    /// Whether an Emacs server can change them.
    let isEmacsServerRunning: Bool
}

/// Scans the org directory again and again, and keeps the reminders in step
/// with its tasks. Org stays the only place that holds the tasks.
@MainActor
final class TaskReminderMonitor {
    /// The time between two scans. A change in Emacs reaches the reminders
    /// within this time.
    nonisolated static let scanInterval: TimeInterval = 300

    /// The last finished scan.
    var lastScan: OrgTaskScan { loader.cachedItems.first ?? .empty }
    /// Receives each scan.
    var onScanned: (OrgTaskScan) -> Void = { _ in }

    // Each load is a list of one scan.
    private let loader: BackgroundListLoader<String, OrgTaskScan>
    private var timer: Timer?

    /// Creates a monitor of the org directory at the path that
    /// `readOrgDirectoryPath` returns at each scan. `checkEmacsServer` runs on
    /// the background queue of the scan.
    init(
        catalog: OrgTaskCatalog,
        scheduler: TaskReminderScheduler,
        checkEmacsServer: @escaping () -> Bool,
        readOrgDirectoryPath: @escaping () -> String,
        now: @escaping () -> Date = Date.init
    ) {
        loader = BackgroundListLoader(
            queueLabel: "com.garaemon.Something.taskList",
            readKey: readOrgDirectoryPath,
            makeLoadFunction: {
                { path in
                    let orgDirectory = URL(fileURLWithPath: path, isDirectory: true)
                    return [
                        OrgTaskScan(
                            tasks: catalog.loadTasks(orgDirectory),
                            isEmacsServerRunning: checkEmacsServer()
                        )
                    ]
                }
            }
        )
        loader.onItemsLoaded = { [weak self] scans in
            guard let scan = scans.first else { return }
            self?.onScanned(scan)
            scheduler.sync(TaskReminderPlanner.makeReminders(for: scan.tasks, now: now()))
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
