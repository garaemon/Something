import XCTest

@testable import Something

@MainActor
final class CheckInPresenterTests: XCTestCase {
    private let screen = CGRect(x: 100, y: 50, width: 1000, height: 700)
    private let question = CheckInQuestion(text: "Done?", detail: "today", task: nil)

    private func show(
        with presenter: CheckInPresenter, buttons: [CheckInButton] = []
    ) -> CheckInPanel? {
        presenter.show(question, buttons: buttons, model: .default, within: screen)
        return presenter.panel
    }

    func test_should_stand_at_bottom_right_of_screen() {
        let frame = CheckInPanelLayout.frame(within: screen)

        XCTAssertEqual(frame.maxX, screen.maxX)
        XCTAssertEqual(frame.minY, screen.minY)
        XCTAssertTrue(screen.contains(frame))
    }

    func test_should_show_panel_that_takes_no_keys() throws {
        let presenter = CheckInPresenter()
        defer { presenter.close() }

        let panel = try XCTUnwrap(show(with: presenter))

        XCTAssertTrue(panel.isVisible)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.hidesOnDeactivate)
        XCTAssertFalse(panel.ignoresMouseEvents)
        XCTAssertEqual(panel.contentView?.acceptsFirstMouse(for: nil), true)
    }

    func test_should_become_visible_without_first_frame() throws {
        let presenter = CheckInPresenter(revealTimeout: 0.05)
        defer { presenter.close() }

        let panel = try XCTUnwrap(show(with: presenter))

        runMainLoop(until: { panel.alphaValue == 1 })
    }

    func test_should_replace_question_and_leave_when_ignored() throws {
        let presenter = CheckInPresenter(displayDuration: 0.1)

        let firstPanel = try XCTUnwrap(show(with: presenter))
        let secondPanel = try XCTUnwrap(show(with: presenter))

        XCTAssertFalse(firstPanel.isVisible)
        XCTAssertTrue(secondPanel.isVisible)
        runMainLoop(until: { presenter.panel == nil && !secondPanel.isVisible })
    }

    func test_should_answer_only_with_emacs_server() {
        let appDelegate = AppDelegate()
        let task = OrgTask(
            title: "milk", keyword: "TODO", isOpen: true, schedule: nil,
            location: OrgTaskLocation(fileURL: URL(fileURLWithPath: "/a.org"), lineNumber: 1),
            headingLine: "* TODO milk")
        let taskQuestion = CheckInQuestion(text: "Done?", detail: nil, task: task)

        let titles = [true, false].map { isRunning in
            appDelegate.makeCheckInButtons(
                for: taskQuestion,
                scan: OrgTaskScan(tasks: [task], isEmacsServerRunning: isRunning)
            ).map(\.title)
        }

        XCTAssertEqual(titles, [["Done", "Tomorrow", "Not Doing"], ["Open in Emacs"]])
        XCTAssertTrue(appDelegate.makeCheckInButtons(for: question, scan: .empty).isEmpty)
    }

    func test_should_show_question_from_launcher_command() {
        let appDelegate = AppDelegate()
        defer { appDelegate.checkInPresenter.close() }

        appDelegate.startCheckIn()

        XCTAssertNotNil(appDelegate.checkInPresenter.panel)
    }
}
