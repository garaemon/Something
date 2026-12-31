import XCTest

@testable import Something

final class CheckInQuestionTests: XCTestCase {
    // 2026-11-18 12:00 in UTC, a Wednesday.
    private let now = Date(timeIntervalSince1970: 1_795_003_200)

    private func makeQuestion(_ tasks: [OrgTask]) -> CheckInQuestion {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return CheckInQuestion.make(for: tasks, now: now, calendar: calendar)
    }

    private func makeTask(
        _ title: String, hours: Double?, hasTime: Bool = true, isOpen: Bool = true
    ) -> OrgTask {
        OrgTask(
            title: title, keyword: "TODO", isOpen: isOpen,
            schedule: hours.map {
                TaskSchedule(date: now.addingTimeInterval($0 * 3600), hasTime: hasTime)
            },
            location: OrgTaskLocation(fileURL: URL(fileURLWithPath: "/a.org"), lineNumber: 1),
            headingLine: "* TODO \(title)")
    }

    func test_should_ask_about_open_task_that_came_due_last() {
        let question = makeQuestion([
            makeTask("overdue", hours: -48),
            makeTask("recent", hours: -1),
            makeTask("done", hours: -0.5, isOpen: false),
            makeTask("later", hours: 1),
            makeTask("undated", hours: nil),
        ])

        XCTAssertEqual(question.task?.title, "recent")
        XCTAssertEqual(question.text, "Did you finish “recent”?")
        XCTAssertEqual(question.detail, "today 11:00")
    }

    func test_should_ask_about_task_of_today_without_time() {
        let question = makeQuestion([makeTask("today", hours: -12, hasTime: false)])

        XCTAssertEqual(question.detail, "today")
    }

    func test_should_say_so_when_nothing_is_due() {
        let question = makeQuestion([makeTask("later", hours: 1)])

        XCTAssertNil(question.task)
        XCTAssertNil(question.detail)
    }

    func test_should_list_check_in_for_matching_query_only() {
        var startCount = 0
        let source = CheckInSource(startCheckIn: { startCount += 1 })

        source.makeCandidates(matching: "check in").first?.defaultAction?.perform()

        XCTAssertEqual(startCount, 1)
        XCTAssertTrue(source.makeCandidates(matching: " ").isEmpty)
        XCTAssertTrue(source.makeCandidates(matching: "safari").isEmpty)
    }
}
