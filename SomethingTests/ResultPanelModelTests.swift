import Combine
import XCTest

@testable import Something

@MainActor
final class ResultPanelModelTests: XCTestCase {
    private struct StreamFailure: LocalizedError {
        var errorDescription: String? { "network down" }
    }

    private func makeModel() -> ResultPanelModel {
        ResultPanelModel(title: "Proofread", actions: [])
    }

    func test_should_be_idle_before_a_stream_starts() {
        XCTAssertEqual(makeModel().state, .idle)
    }

    func test_should_be_loading_as_soon_as_a_stream_starts() {
        let model = makeModel()
        let controlled = AsyncThrowingStream<String, Error>.makeStream()

        model.start(stream: controlled.stream)

        XCTAssertEqual(model.state, .loading)
    }

    func test_should_accumulate_chunks_into_the_finished_text() async {
        let model = makeModel()
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)

        controlled.continuation.yield("Hello, ")
        controlled.continuation.yield("world")
        controlled.continuation.finish()
        await model.waitUntilDone()

        XCTAssertEqual(model.state, .finished("Hello, world"))
    }

    func test_should_show_streaming_text_before_the_stream_ends() async {
        let model = makeModel()
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)

        let didStream = expectation(description: "streaming state")
        let subscription = model.$state.sink { state in
            if state == .streaming("partial") { didStream.fulfill() }
        }
        controlled.continuation.yield("partial")
        await fulfillment(of: [didStream], timeout: 5)

        XCTAssertEqual(model.state, .streaming("partial"))
        subscription.cancel()
        controlled.continuation.finish()
    }

    func test_should_finish_with_empty_text_for_an_empty_stream() async {
        let model = makeModel()
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)

        controlled.continuation.finish()
        await model.waitUntilDone()

        XCTAssertEqual(model.state, .finished(""))
    }

    func test_should_fail_with_the_error_message_when_the_stream_throws() async {
        let model = makeModel()
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)

        controlled.continuation.yield("partial")
        controlled.continuation.finish(throwing: StreamFailure())
        await model.waitUntilDone()

        XCTAssertEqual(model.state, .failed("network down"))
    }

    func test_should_return_to_idle_when_cancelled() async {
        let model = makeModel()
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)

        model.cancel()
        controlled.continuation.yield("late")
        controlled.continuation.finish()
        await model.waitUntilDone()

        XCTAssertEqual(model.state, .idle)
    }

    func test_should_replace_the_previous_stream_when_started_again() async {
        let model = makeModel()
        let first = AsyncThrowingStream<String, Error>.makeStream()
        let second = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: first.stream)

        model.start(stream: second.stream)
        first.continuation.yield("stale")
        first.continuation.finish()
        second.continuation.yield("fresh")
        second.continuation.finish()
        await model.waitUntilDone()

        XCTAssertEqual(model.state, .finished("fresh"))
    }

    func test_should_expose_text_for_streaming_and_finished_states_only() {
        XCTAssertNil(ResultPanelState.loading.text)
        XCTAssertNil(ResultPanelState.failed("x").text)
        XCTAssertEqual(ResultPanelState.streaming("a").text, "a")
        XCTAssertEqual(ResultPanelState.finished("b").text, "b")
    }

    func test_should_pass_the_current_text_to_an_action() async {
        var receivedText: String?
        let action = ResultAction(title: "Copy", perform: { receivedText = $0 })
        let model = ResultPanelModel(title: "T", actions: [action])
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)
        controlled.continuation.yield("body")
        controlled.continuation.finish()
        await model.waitUntilDone()

        model.perform(action)

        XCTAssertEqual(receivedText, "body")
    }

    func test_should_not_run_an_action_without_text() {
        var didRun = false
        let action = ResultAction(title: "Copy", perform: { _ in didRun = true })
        let model = ResultPanelModel(title: "T", actions: [action])

        model.perform(action)

        XCTAssertFalse(didRun)
    }

    func test_should_deallocate_a_panel_whose_stream_never_ends() async {
        let (stream, _) = AsyncThrowingStream<String, Error>.makeStream()
        var model: ResultPanelModel? = ResultPanelModel(title: "T", actions: [])
        weak var weakModel = model
        model?.start(stream: stream)
        await Task.yield()

        model = nil

        XCTAssertNil(weakModel)
    }

    func test_should_run_the_first_action_as_the_default_once_finished() async {
        var receivedTitles: [String] = []
        let actions = ["First", "Second"].map { title in
            ResultAction(title: title, perform: { _ in receivedTitles.append(title) })
        }
        let model = ResultPanelModel(title: "T", actions: actions)
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)
        controlled.continuation.yield("body")
        controlled.continuation.finish()
        await model.waitUntilDone()

        let didRun = model.performDefaultAction()

        XCTAssertTrue(didRun)
        XCTAssertEqual(receivedTitles, ["First"])
    }

    func test_should_not_run_the_default_action_before_the_text_is_finished() {
        var didPerform = false
        let action = ResultAction(title: "Copy", perform: { _ in didPerform = true })
        let model = ResultPanelModel(title: "T", actions: [action])
        model.start(stream: AsyncThrowingStream<String, Error>.makeStream().stream)

        let didRun = model.performDefaultAction()

        XCTAssertFalse(didRun)
        XCTAssertFalse(didPerform)
    }

    func test_should_show_the_built_in_copy_without_a_copy_action() {
        let panel = ResultPanelModel(title: "t", actions: [ResultAction(title: "Paste", perform: { _ in })])

        XCTAssertTrue(panel.showsBuiltInCopy)
    }

    func test_should_hide_the_built_in_copy_when_an_action_copies() {
        let copyAction = ResultAction(title: "Copy Text", replacesBuiltInCopy: true, perform: { _ in })
        let panel = ResultPanelModel(title: "t", actions: [copyAction])

        XCTAssertFalse(panel.showsBuiltInCopy)
    }
}

@MainActor
final class ResultPanelFinishedActionTests: XCTestCase {
    private func makeStreamingModel(action: ResultAction) async -> ResultPanelModel {
        let model = ResultPanelModel(title: "Proofread", actions: [action])
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)
        let didStream = expectation(description: "streaming state")
        let subscription = model.$state.sink { state in
            if state == .streaming("I have") { didStream.fulfill() }
        }
        controlled.continuation.yield("I have")
        await fulfillment(of: [didStream], timeout: 5)
        subscription.cancel()
        return model
    }

    func test_should_not_run_an_action_that_needs_the_finished_text_while_streaming() async {
        var performedTexts: [String] = []
        let action = ResultAction(title: "Explain", requiresFinishedText: true, perform: { performedTexts.append($0) })
        let model = await makeStreamingModel(action: action)

        model.perform(action)

        XCTAssertEqual(performedTexts, [])
    }

    func test_should_disable_an_action_that_needs_the_finished_text_while_streaming() async {
        let action = ResultAction(title: "Explain", requiresFinishedText: true, perform: { _ in })
        let model = await makeStreamingModel(action: action)

        XCTAssertFalse(model.canPerform(action))
    }

    func test_should_enable_an_ordinary_action_while_streaming() async {
        let action = ResultAction(title: "Copy", perform: { _ in })
        let model = await makeStreamingModel(action: action)

        XCTAssertTrue(model.canPerform(action))
    }
}

@MainActor
final class ResultPanelChangeTests: XCTestCase {
    private func makeFinishedModel(changeBaseText: String?, answer: String) async -> ResultPanelModel {
        let model = ResultPanelModel(title: "Proofread", changeBaseText: changeBaseText, actions: [])
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)
        controlled.continuation.yield(answer)
        controlled.continuation.finish()
        await model.waitUntilDone()
        return model
    }

    func test_should_list_the_changes_against_the_base_text_when_finished() async {
        let model = await makeFinishedModel(changeBaseText: " i has\n", answer: "i have\n")

        XCTAssertEqual(model.changes, [.unchanged("i "), .removed("has"), .inserted("have")])
    }

    func test_should_drop_the_changes_when_a_new_stream_starts() async {
        let model = await makeFinishedModel(changeBaseText: "i has", answer: "i have")

        model.start(stream: AsyncThrowingStream<String, Error>.makeStream().stream)

        XCTAssertNil(model.changes)
    }

    func test_should_drop_the_changes_on_cancel() async {
        let model = await makeFinishedModel(changeBaseText: "i has", answer: "i have")

        model.cancel()
        await model.waitUntilDone()

        XCTAssertNil(model.changes)
    }

    func test_should_list_no_changes_for_an_unchanged_answer() async {
        let model = await makeFinishedModel(changeBaseText: "I have a pen.", answer: "I have a pen.\n")

        XCTAssertNil(model.changes)
    }

    func test_should_list_no_changes_without_a_base_text() async {
        let model = await makeFinishedModel(changeBaseText: nil, answer: "i have")

        XCTAssertNil(model.changes)
    }

    func test_should_list_no_changes_while_streaming() async {
        let model = ResultPanelModel(title: "Proofread", changeBaseText: "i has", actions: [])
        let controlled = AsyncThrowingStream<String, Error>.makeStream()
        model.start(stream: controlled.stream)
        let didStream = expectation(description: "streaming state")
        let subscription = model.$state.sink { state in
            if state == .streaming("i have") { didStream.fulfill() }
        }

        controlled.continuation.yield("i have")
        await fulfillment(of: [didStream], timeout: 5)

        XCTAssertNil(model.changes)
        subscription.cancel()
        controlled.continuation.finish()
    }
}
