import XCTest

@testable import Something

@MainActor
final class AddTaskSourceTests: XCTestCase {
    func test_should_list_nothing_for_empty_query() {
        let source = AddTaskSource(captureTask: { _ in })

        XCTAssertTrue(source.makeCandidates(matching: "  ").isEmpty)
    }

    func test_should_list_add_task_row_with_query() {
        let source = AddTaskSource(captureTask: { _ in })

        let candidate = source.makeCandidates(matching: "buy milk").first

        XCTAssertEqual(candidate?.name, "Add task: buy milk")
        XCTAssertEqual(candidate?.kind, .task)
    }

    func test_should_capture_trimmed_query_on_default_action() {
        var capturedTitle: String?
        let source = AddTaskSource(captureTask: { capturedTitle = $0.title })

        source.makeCandidates(matching: " buy milk ").first?.defaultAction?.perform()

        XCTAssertEqual(capturedTitle, "buy milk")
    }

    func test_should_show_and_capture_date_of_query() {
        var capturedTask: TaskDraft?
        let source = makeSourceOnFixedDay(captureTask: { capturedTask = $0 })

        let candidate = source.makeCandidates(matching: "buy milk tomorrow 9am").first
        candidate?.defaultAction?.perform()

        XCTAssertEqual(candidate?.name, "Add task: buy milk (tomorrow 09:00)")
        XCTAssertEqual(
            capturedTask,
            TaskDraft(
                title: "buy milk",
                // 2026-11-18 09:00 in UTC.
                schedule: TaskSchedule(
                    date: Date(timeIntervalSince1970: 1_794_992_400), hasTime: true)))
    }

    func test_should_capture_whole_query_without_date_on_second_action() {
        var capturedTask: TaskDraft?
        let source = makeSourceOnFixedDay(captureTask: { capturedTask = $0 })

        let actions = source.makeCandidates(matching: "watch tomorrow never dies").first?.actions
        actions?.last?.perform()

        XCTAssertEqual(actions?.map(\.title), ["Add Task", "Add Without Date"])
        XCTAssertEqual(capturedTask, TaskDraft(title: "watch tomorrow never dies", schedule: nil))
    }

    // 2026-11-17 21:04 in UTC, a Tuesday.
    private func makeSourceOnFixedDay(
        captureTask: @escaping (TaskDraft) -> Void
    ) -> AddTaskSource {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return AddTaskSource(
            now: { Date(timeIntervalSince1970: 1_794_949_440) },
            calendar: calendar,
            captureTask: captureTask
        )
    }

    func test_should_capture_from_any_row_with_capture_key() {
        var capturedTitle: String?
        let viewModel = LauncherViewModel(sources: [
            WebSearchSource(engines: [.google], openURL: { _ in }),
            AddTaskSource(captureTask: { capturedTitle = $0.title }),
        ])
        viewModel.query = "buy milk"

        let didCapture = viewModel.activateTaskCapture()

        XCTAssertTrue(didCapture)
        XCTAssertEqual(capturedTitle, "buy milk")
    }

    func test_should_not_capture_for_empty_query() {
        let viewModel = LauncherViewModel(sources: [AddTaskSource(captureTask: { _ in })])

        XCTAssertFalse(viewModel.activateTaskCapture())
    }

    func test_should_list_add_task_after_web_searches() {
        let viewModel = LauncherViewModel(sources: [
            WebSearchSource(engines: [.google], openURL: { _ in }),
            AddTaskSource(captureTask: { _ in }),
        ])

        viewModel.query = "x"

        XCTAssertEqual(viewModel.candidates.last?.name, "Add task: x")
    }
}
