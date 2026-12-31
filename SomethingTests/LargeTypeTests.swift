import SwiftUI
import XCTest

@testable import Something

final class LargeTypeLayoutTests: XCTestCase {
    private let area = CGSize(width: 568, height: 320)

    func test_should_use_maximum_size_for_single_character() {
        XCTAssertEqual(
            LargeTypeLayout.findFontSize(for: "鬱", fitting: area), LargeTypeLayout.maximumFontSize)
    }

    func test_should_shrink_longer_text_only_as_needed() {
        let shortTextSize = LargeTypeLayout.findFontSize(for: "薔薇と檸檬と鬱", fitting: area)
        let longTextSize = LargeTypeLayout.findFontSize(
            for: String(repeating: "薔薇と檸檬と鬱", count: 6), fitting: area)

        XCTAssertLessThan(longTextSize, shortTextSize)
        XCTAssertGreaterThan(longTextSize, LargeTypeLayout.minimumFontSize)
    }

    func test_should_keep_word_on_one_line() {
        let word = "internationalization"

        let size = LargeTypeLayout.findFontSize(for: word, fitting: area)

        let width = (word as NSString)
            .size(withAttributes: [.font: LargeTypeLayout.makeFont(size: size)]).width
        XCTAssertLessThanOrEqual(width, area.width)
    }

    func test_should_use_minimum_size_when_nothing_fits() {
        XCTAssertEqual(
            LargeTypeLayout.findFontSize(for: "鬱", fitting: .zero), LargeTypeLayout.minimumFontSize)
    }
}

@MainActor
final class LargeTypeStateTests: XCTestCase {
    private var capturedCount = 0

    private func makeViewModel(query: String) -> LauncherViewModel {
        let viewModel = LauncherViewModel(sources: [
            WebSearchSource(engines: [.google, .googleAIMode], openURL: { _ in }),
            AddTaskSource(captureTask: { _ in self.capturedCount += 1 }),
        ])
        viewModel.query = query
        return viewModel
    }

    func test_should_show_trimmed_query_and_keep_highlight_on_return_to_list() {
        let viewModel = makeViewModel(query: " 鬱 ")
        viewModel.moveSelection(by: 1)

        viewModel.toggleLargeType()

        XCTAssertTrue(viewModel.isShowingLargeType)
        XCTAssertEqual(viewModel.largeTypeText, "鬱")

        viewModel.toggleLargeType()

        XCTAssertFalse(viewModel.isShowingLargeType)
        XCTAssertEqual(viewModel.query, " 鬱 ")
        XCTAssertEqual(viewModel.selectedIndex, 1)
    }

    func test_should_not_show_blank_query() {
        let viewModel = makeViewModel(query: "  ")

        viewModel.toggleLargeType()

        XCTAssertFalse(viewModel.isShowingLargeType)
    }

    func test_should_not_show_over_action_list() {
        let viewModel = makeViewModel(query: "鬱")
        viewModel.showActions()

        viewModel.toggleLargeType()

        XCTAssertFalse(viewModel.isShowingLargeType)
    }

    func test_should_ignore_row_keys_while_showing() {
        let viewModel = makeViewModel(query: "鬱")
        viewModel.toggleLargeType()

        viewModel.moveSelection(by: 1)

        XCTAssertEqual(viewModel.selectedIndex, 0)
        XCTAssertFalse(viewModel.showActions())
        XCTAssertFalse(viewModel.activateSelection())
        XCTAssertFalse(viewModel.activateTaskCapture())
        XCTAssertEqual(capturedCount, 0)
    }

    func test_should_follow_typing_until_query_is_blank() {
        let viewModel = makeViewModel(query: "鬱")
        viewModel.toggleLargeType()

        viewModel.query = "鬱蒼"
        XCTAssertTrue(viewModel.isShowingLargeType)
        XCTAssertEqual(viewModel.largeTypeText, "鬱蒼")

        viewModel.query = ""
        XCTAssertFalse(viewModel.isShowingLargeType)
    }

    func test_should_leave_large_type_before_closing_launcher() {
        let viewModel = makeViewModel(query: "鬱")
        viewModel.toggleLargeType()

        XCTAssertTrue(viewModel.returnToCandidates())
        XCTAssertFalse(viewModel.isShowingLargeType)
        XCTAssertFalse(viewModel.returnToCandidates())
    }

    func test_should_return_from_action_list_and_result_panel() {
        let viewModel = makeViewModel(query: "鬱")
        viewModel.showActions()

        XCTAssertTrue(viewModel.returnToCandidates())
        XCTAssertFalse(viewModel.isShowingActions)

        viewModel.showResult(title: "x", stream: AsyncThrowingStream { $0.finish() }, actions: [])

        XCTAssertTrue(viewModel.returnToCandidates())
        XCTAssertNil(viewModel.resultPanel)
    }

    func test_should_render_text() {
        let hostingView = NSHostingView(rootView: LargeTypeView(text: "鬱"))
        hostingView.frame = CGRect(x: 0, y: 0, width: 600, height: 350)

        hostingView.layoutSubtreeIfNeeded()

        XCTAssertEqual(hostingView.frame.size, CGSize(width: 600, height: 350))
    }
}
