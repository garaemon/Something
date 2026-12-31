import XCTest

@testable import Something

@MainActor
final class TaskReminderTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_794_960_000)

    private static let location = OrgTaskLocation(
        fileURL: URL(fileURLWithPath: "/a.org"), lineNumber: 1)

    /// Records what the scheduler asks of the notification center.
    @MainActor
    private final class FakeCenter {
        var pendingIDs: [String] = []
        var isAuthorized = true
        var addError: Error?
        var authorizationError: Error?
        var addedTitles: [String] = []
        var missingPermissionReportCount = 0
        var authorizationRequestCount = 0

        func makeCenter() -> ReminderNotificationCenter {
            ReminderNotificationCenter(
                loadPendingIDs: { @MainActor in self.pendingIDs },
                requestAuthorization: { @MainActor in
                    self.authorizationRequestCount += 1
                    if let authorizationError = self.authorizationError {
                        throw authorizationError
                    }
                    return self.isAuthorized
                },
                add: { @MainActor reminder in
                    if let addError = self.addError { throw addError }
                    self.pendingIDs.append(reminder.id)
                    self.addedTitles.append(reminder.title)
                },
                removePending: { ids in
                    MainActor.assumeIsolated { self.pendingIDs.removeAll { ids.contains($0) } }
                },
                reportMissingPermission: { self.missingPermissionReportCount += 1 }
            )
        }
    }

    private func makeTask(
        _ title: String, after seconds: TimeInterval, hasTime: Bool = true, isOpen: Bool = true
    ) -> OrgTask {
        OrgTask(
            title: title, keyword: isOpen ? "TODO" : "DONE", isOpen: isOpen,
            schedule: TaskSchedule(date: now.addingTimeInterval(seconds), hasTime: hasTime),
            location: Self.location, headingLine: "")
    }

    private func makeReminder(_ title: String, after seconds: TimeInterval = 60) -> TaskReminder {
        TaskReminder(title: title, date: now.addingTimeInterval(seconds))
    }

    func test_should_remind_of_open_tasks_with_time_in_future() {
        let reminders = TaskReminderPlanner.makeReminders(
            for: [
                makeTask("later", after: 7200),
                makeTask("soon", after: 60),
                makeTask("soon", after: 60),
                makeTask("past", after: -60),
                makeTask("day only", after: 60, hasTime: false),
                makeTask("done", after: 60, isOpen: false),
                OrgTask(title: "undated", keyword: "TODO", isOpen: true, schedule: nil, location: Self.location, headingLine: ""),
            ],
            now: now)

        XCTAssertEqual(reminders, [makeReminder("soon"), makeReminder("later", after: 7200)])
    }

    func test_should_keep_only_next_reminders_over_limit() {
        let tasks = (1...60).reversed().map { makeTask("task \($0)", after: Double($0) * 60) }

        let reminders = TaskReminderPlanner.makeReminders(for: tasks, now: now)

        XCTAssertEqual(reminders.count, TaskReminderPlanner.maximumReminderCount)
        XCTAssertEqual(reminders.first?.title, "task 1")
    }

    func test_should_add_missing_and_remove_outdated_reminders() async {
        let center = FakeCenter()
        let kept = makeReminder("kept")
        let added = makeReminder("added")
        center.pendingIDs = ["other notification", makeReminder("outdated").id, kept.id]
        let scheduler = TaskReminderScheduler(center: center.makeCenter())

        await scheduler.sync([kept, added]).value

        XCTAssertEqual(center.pendingIDs, ["other notification", kept.id, added.id])
    }

    func test_should_not_ask_for_permission_without_new_reminder() async {
        let center = FakeCenter()
        let scheduler = TaskReminderScheduler(center: center.makeCenter())

        await scheduler.sync([]).value

        XCTAssertEqual(center.authorizationRequestCount, 0)
    }

    func test_should_add_nothing_without_permission_or_after_failure() async {
        let center = FakeCenter()
        let scheduler = TaskReminderScheduler(center: center.makeCenter())

        center.isAuthorized = false
        await scheduler.sync([makeReminder("a")]).value
        center.isAuthorized = true
        center.addError = CocoaError(.featureUnsupported)
        await scheduler.sync([makeReminder("a")]).value

        XCTAssertEqual(center.authorizationRequestCount, 2)
        XCTAssertTrue(center.pendingIDs.isEmpty)
    }

    func test_should_set_reminder_on_next_sync_after_macos_refused() async {
        let center = FakeCenter()
        let scheduler = TaskReminderScheduler(center: center.makeCenter())

        center.authorizationError = CocoaError(.featureUnsupported)
        await scheduler.sync([makeReminder("a")]).value
        XCTAssertTrue(center.pendingIDs.isEmpty)
        center.authorizationError = nil
        await scheduler.sync([makeReminder("a")]).value

        XCTAssertEqual(center.pendingIDs, [makeReminder("a").id])
    }

    func test_should_report_missing_permission_once() async {
        let center = FakeCenter()
        center.isAuthorized = false
        let scheduler = TaskReminderScheduler(center: center.makeCenter())

        await scheduler.sync([]).value
        XCTAssertEqual(center.missingPermissionReportCount, 0)
        await scheduler.sync([makeReminder("a")]).value
        await scheduler.sync([makeReminder("a")]).value

        XCTAssertEqual(center.missingPermissionReportCount, 1)
    }

    func test_should_show_late_reminder_once() async {
        let center = FakeCenter()
        let answeredAt = now.addingTimeInterval(300)
        let scheduler = TaskReminderScheduler(center: center.makeCenter(), now: { answeredAt })

        await scheduler.sync([makeReminder("late")]).value
        // A notification that shows leaves the pending ones.
        center.pendingIDs = []
        await scheduler.sync([makeReminder("late")]).value

        XCTAssertEqual(center.addedTitles, ["late"])
    }

    func test_should_end_with_last_of_overlapping_syncs() async {
        let center = FakeCenter()
        let scheduler = TaskReminderScheduler(center: center.makeCenter())

        scheduler.sync([makeReminder("old")])
        await scheduler.sync([makeReminder("new")]).value

        XCTAssertEqual(center.pendingIDs, [makeReminder("new").id])
    }

    func test_should_sync_tasks_of_org_directory_again_and_again() {
        let center = FakeCenter()
        let title = LockedTitle("first")
        let monitor = TaskReminderMonitor(
            catalog: OrgTaskCatalog(loadTasks: { [now, location = Self.location] directory in
                [
                    OrgTask(
                        title: "\(directory.path) \(title.value)", keyword: "TODO", isOpen: true,
                        schedule: TaskSchedule(date: now.addingTimeInterval(60), hasTime: true),
                        location: location, headingLine: "")
                ]
            }),
            scheduler: TaskReminderScheduler(center: center.makeCenter()),
            checkEmacsServer: { false },
            readOrgDirectoryPath: { "/org" },
            now: { [now] in now })

        monitor.start(interval: 0.05)
        runMainLoop(until: { center.pendingIDs == [makeReminder("/org first").id] })
        title.value = "second"

        runMainLoop(until: { center.pendingIDs == [makeReminder("/org second").id] })
    }

    func test_should_start_reminders_for_org_directory_of_settings() {
        let suiteName = "TaskReminderTests.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suiteName) }
        let appDelegate = AppDelegate()
        appDelegate.settings = AppSettings(userDefaults: UserDefaults(suiteName: suiteName)!)
        appDelegate.settings.orgDirectoryPath = "/my/org"
        let scanned = expectation(description: "the org directory of the settings is scanned")
        scanned.assertForOverFulfill = false

        appDelegate.startTaskReminders(
            center: FakeCenter().makeCenter(),
            catalog: OrgTaskCatalog(loadTasks: { directory in
                if directory.path == "/my/org" { scanned.fulfill() }
                return []
            }),
            checkEmacsServer: { true })

        wait(for: [scanned], timeout: 5)
        runMainLoop(until: {
            appDelegate.taskReminderMonitor?.lastScan.isEmacsServerRunning == true
        })
    }

    func test_should_offer_changes_only_with_emacs_server() {
        let appDelegate = AppDelegate()
        let task = makeTask("milk", after: 60)

        let actionCounts = [true, false].map { isRunning in
            appDelegate.makeTaskSource(OrgTaskScan(tasks: [task], isEmacsServerRunning: isRunning))
                .makeCandidates(matching: "milk").first?.actions.count
        }

        XCTAssertEqual(actionCounts, [3, 1])
    }
}

private final class LockedTitle: @unchecked Sendable {
    private let lock = NSLock()
    private var title: String

    init(_ title: String) { self.title = title }

    var value: String {
        get { lock.withLock { title } }
        set { lock.withLock { title = newValue } }
    }
}
