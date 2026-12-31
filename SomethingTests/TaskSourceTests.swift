import XCTest

@testable import Something

@MainActor
final class TaskSourceTests: XCTestCase {
    // 2026-11-18 00:00 in UTC, a Wednesday.
    private let now = Date(timeIntervalSince1970: 1_794_960_000)
    private var openedTitles: [String] = []
    private var changes: [String] = []

    private func makeTask(
        _ title: String, line: Int, dayOffset: Double? = nil, isOpen: Bool = true
    ) -> OrgTask {
        OrgTask(
            title: title, keyword: isOpen ? "TODO" : "DONE", isOpen: isOpen,
            schedule: dayOffset.map {
                TaskSchedule(date: now.addingTimeInterval($0 * 86400), hasTime: false)
            },
            location: OrgTaskLocation(
                fileURL: URL(fileURLWithPath: "/org/a.org"), lineNumber: line),
            headingLine: "* TODO \(title)")
    }

    private func makeSource(_ tasks: [OrgTask]) -> TaskSource {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return TaskSource(
            tasks: tasks, now: now, calendar: calendar,
            openTask: { self.openedTitles.append($0.title) },
            changeTask: { self.changes.append("\($0) \($1.title)") })
    }

    private var sampleTasks: [OrgTask] {
        [
            makeTask("buy undated milk", line: 1),
            makeTask("buy later milk", line: 2, dayOffset: 2),
            makeTask("buy overdue milk", line: 3, dayOffset: -2),
            makeTask("buy done milk", line: 4, dayOffset: 0, isOpen: false),
            makeTask("buy milk today", line: 5, dayOffset: 0),
            makeTask("call bob", line: 6, dayOffset: 0),
        ]
    }

    func test_should_list_matching_open_tasks_by_date() {
        let candidates = makeSource(sampleTasks).makeCandidates(matching: "MILK buy")

        XCTAssertEqual(
            candidates.map(\.name),
            [
                "buy overdue milk (Mon, Nov 16)", "buy milk today (today)",
                "buy later milk (Fri, Nov 20)", "buy undated milk",
            ])
        XCTAssertEqual(candidates.first?.kind, .task)
    }

    func test_should_list_nothing_for_empty_query() {
        XCTAssertTrue(makeSource(sampleTasks).makeCandidates(matching: " ").isEmpty)
    }

    func test_should_list_every_open_task_for_keyword() {
        let source = makeSource(sampleTasks)

        XCTAssertEqual(source.makeCandidates(matching: "todo").count, 5)
        XCTAssertEqual(
            source.makeCandidates(matching: "todo bob").map(\.name), ["call bob (today)"])
    }

    func test_should_limit_rows() {
        let tasks = (1...60).map { makeTask("task", line: $0) }

        XCTAssertEqual(
            makeSource(tasks).makeCandidates(matching: "task").count, TaskSource.candidateLimit)
    }

    func test_should_open_task_on_default_action() {
        makeSource(sampleTasks).makeCandidates(matching: "bob").first?.defaultAction?.perform()

        XCTAssertEqual(openedTitles, ["call bob"])
    }

    func test_should_change_task_on_other_actions() {
        let actions = makeSource(sampleTasks).makeCandidates(matching: "bob").first?.actions ?? []

        XCTAssertEqual(
            actions.map(\.title), ["Open in Emacs", "Mark as Done", "Move to Tomorrow", "Mark as Cancelled"])
        actions.dropFirst().forEach { $0.perform() }
        XCTAssertEqual(changes, ["markDone call bob", "moveToTomorrow call bob", "cancel call bob"])
        XCTAssertTrue(openedTitles.isEmpty)
    }

    func test_should_build_emacsclient_command() {
        let location = OrgTaskLocation(
            fileURL: URL(fileURLWithPath: "/org/my notes.org"), lineNumber: 12)
        let executable = EmacsClient.findExecutable(
            among: ["/missing/emacsclient", "/found/emacsclient"].map { URL(fileURLWithPath: $0) },
            isExecutable: { $0.path.hasPrefix("/found") })

        XCTAssertEqual(executable?.path, "/found/emacsclient")
        XCTAssertEqual(
            EmacsClient.makeOpenArguments(for: location), ["--no-wait", "+12", "/org/my notes.org"])
        XCTAssertEqual(EmacsClient.makeEvaluateArguments(for: "(+ 1 2)"), ["--eval", "(+ 1 2)"])
        XCTAssertEqual(
            EmacsClient.makeEnvironment(from: ["ALTERNATE_EDITOR": "", "HOME": "/me"]),
            ["HOME": "/me"])
    }
}
