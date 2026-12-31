import XCTest

@testable import Something

final class OrgTaskChangeTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    // 2026-12-31 23:00 in UTC.
    private let now = Date(timeIntervalSince1970: 1_798_758_000)

    private func makeExpression(
        _ change: OrgTaskChange, path: String = "/org/a.org", headingLine: String = "* TODO milk"
    ) -> String {
        let task = OrgTask(
            title: "", keyword: "TODO", isOpen: true, schedule: nil,
            location: OrgTaskLocation(fileURL: URL(fileURLWithPath: path), lineNumber: 7),
            headingLine: headingLine)
        return change.makeExpression(for: task, now: now, calendar: calendar)
    }

    func test_should_quote_text_as_ascii_lisp_string() {
        XCTAssertEqual(OrgTaskChange.quote(#"a "b" \c"#), #""a \"b\" \\c""#)
        XCTAssertEqual(OrgTaskChange.quote("牛\t🥛"), #""\U0000725B\U00000009\U0001F95B""#)
    }

    func test_should_name_heading_to_change() {
        let expression = makeExpression(.markDone, path: "/org/メモ.org", headingLine: "* TODO 牛")

        XCTAssertTrue(expression.contains(#""/org/\U000030E1\U000030E2.org""#))
        XCTAssertTrue(expression.contains(#""* TODO \U0000725B""#))
        XCTAssertTrue(expression.contains("(forward-line (1- 7))"))
        XCTAssertTrue(expression.contains("(org-todo 'done)"))
        XCTAssertTrue(expression.allSatisfy(\.isASCII))
    }

    func test_should_schedule_for_day_after_now() {
        let expression = makeExpression(.moveToTomorrow)

        XCTAssertTrue(expression.contains(#"(concat "2027-01-01""#))
        XCTAssertFalse(expression.contains("org-todo 'done"))
    }

    func test_should_cancel_with_keyword_of_file() {
        let expression = makeExpression(.cancel)

        XCTAssertTrue(expression.contains(#"(string-prefix-p "CANCEL" word)"#))
        XCTAssertTrue(expression.contains("org-done-keywords"))
    }

    func test_should_balance_parentheses() {
        for change in OrgTaskChange.allCases {
            // The regular expression of the time holds the same number of both.
            let expression = makeExpression(change)
            XCTAssertEqual(
                expression.filter { $0 == "(" }.count, expression.filter { $0 == ")" }.count)
        }
    }

    func test_should_read_answer_of_emacs() {
        XCTAssertEqual(OrgTaskChangeOutcome(exitStatus: 0, output: "saved\n"), .saved)
        XCTAssertEqual(OrgTaskChangeOutcome(exitStatus: 0, output: "unsaved\n"), .unsaved)
        XCTAssertEqual(
            OrgTaskChangeOutcome(exitStatus: 1, output: "*ERROR*: The heading is gone\n"),
            .failed("The heading is gone"))
        XCTAssertEqual(
            OrgTaskChangeOutcome(exitStatus: 1, output: ""), .failed("Emacs did not answer"))
    }
}
