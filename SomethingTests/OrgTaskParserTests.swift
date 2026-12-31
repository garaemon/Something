import XCTest

@testable import Something

final class OrgTaskParserTests: XCTestCase {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private let fileURL = URL(fileURLWithPath: "/org/a.org")

    // 2026-11-18 00:00 in UTC.
    private let scheduledDay = Date(timeIntervalSince1970: 1_794_960_000)

    private func parse(_ text: String) -> [OrgTask] {
        OrgTaskParser(calendar: utcCalendar).parse(text, of: fileURL)
    }

    func test_should_read_captured_task() {
        let entry = OrgTaskFormat(calendar: utcCalendar).makeEntry(
            title: "buy milk",
            schedule: TaskSchedule(date: scheduledDay.addingTimeInterval(9 * 3600), hasTime: true),
            at: scheduledDay)

        XCTAssertEqual(
            parse("#+title: 2026-11-18\n" + entry),
            [
                OrgTask(
                    title: "buy milk", keyword: "TODO", isOpen: true,
                    schedule: TaskSchedule(
                        date: scheduledDay.addingTimeInterval(9 * 3600), hasTime: true),
                    location: OrgTaskLocation(fileURL: fileURL, lineNumber: 2),
                    headingLine: "* TODO buy milk :something:")
            ])
    }

    func test_should_read_headings_at_any_depth_and_skip_the_rest() {
        let tasks = parse(
            """
            * journal
            ** TODO [#A] call bob :home:phone:
            some text TODO not a task
            *** DONE pay rent
            *bold* TODO text
            * TODOS are plenty
            """)

        XCTAssertEqual(tasks.map(\.title), ["call bob", "pay rent"])
        XCTAssertEqual(tasks.map(\.isOpen), [true, false])
    }

    func test_should_read_timestamp_forms() {
        let schedules = [
            "SCHEDULED: <2026-11-18 Wed>",
            "SCHEDULED: <2026-11-18 水 09:30 +1w>",
            "DEADLINE: <2026-11-20 Fri> SCHEDULED: <2026-11-18 Wed 9:30-10:30>",
            "SCHEDULED: <2026-11-18>",
            "DEADLINE: <2026-11-20 Fri>",
            "SCHEDULED: [2026-11-18 Wed]",
        ].map { parse("* TODO x\n  \($0)").first?.schedule }

        let day = TaskSchedule(date: scheduledDay, hasTime: false)
        let halfPastNine = TaskSchedule(
            date: scheduledDay.addingTimeInterval(9.5 * 3600), hasTime: true)
        XCTAssertEqual(schedules, [day, halfPastNine, halfPastNine, day, nil, nil])
    }

    func test_should_take_keywords_of_file() {
        let tasks = parse(
            """
            #+TODO: NEXT(n) WAIT(w@/!) | FINISHED(f)
            #+seq_todo: OPEN CLOSED
            * NEXT a
            * FINISHED b
            * OPEN c
            * CLOSED d
            * TODO e
            """)

        XCTAssertEqual(tasks.map(\.title), ["a", "b", "c", "d"])
        XCTAssertEqual(tasks.map(\.isOpen), [true, false, true, false])
    }

    func test_should_scan_agenda_files_without_recursion() throws {
        let orgDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OrgCatalog-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: orgDirectory) }
        for path in [
            "a.org", "org-roam/b.org", "org-roam/daily/c.org", "other/d.org", "e.txt", ".#f.org",
        ] {
            let fileURL = orgDirectory.appendingPathComponent(path)
            try OrgFileSystem.live.writeText("* TODO \(path)\n", fileURL)
        }

        let tasks = OrgTaskCatalog.makeDefault().loadTasks(orgDirectory)

        XCTAssertEqual(tasks.map(\.title), ["a.org", "org-roam/b.org", "org-roam/daily/c.org"])
    }
}
