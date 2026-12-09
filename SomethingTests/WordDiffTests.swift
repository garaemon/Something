import XCTest

@testable import Something

final class WordDiffTests: XCTestCase {
    func test_should_keep_identical_texts_unchanged() {
        XCTAssertEqual(WordDiff.makeChanges(from: "I have a pen.", to: "I have a pen."), [.unchanged("I have a pen.")])
    }

    func test_should_mark_a_replaced_word_as_removed_then_inserted() {
        XCTAssertEqual(
            WordDiff.makeChanges(from: "i has a pen", to: "i have a pen"),
            [.unchanged("i "), .removed("has"), .inserted("have"), .unchanged(" a pen")]
        )
    }

    func test_should_mark_added_punctuation_alone() {
        XCTAssertEqual(
            WordDiff.makeChanges(from: "a pen", to: "a pen."),
            [.unchanged("a pen"), .inserted(".")]
        )
    }

    func test_should_mark_a_removed_word_with_its_space() {
        XCTAssertEqual(
            WordDiff.makeChanges(from: "a very big pen", to: "a big pen"),
            [.unchanged("a "), .removed("very "), .unchanged("big pen")]
        )
    }

    func test_should_insert_everything_into_an_empty_original() {
        XCTAssertEqual(WordDiff.makeChanges(from: "", to: "pen"), [.inserted("pen")])
    }

    func test_should_compare_japanese_by_character() {
        XCTAssertEqual(
            WordDiff.makeChanges(from: "ペンを持つ", to: "ペンが持つ"),
            [.unchanged("ペン"), .removed("を"), .inserted("が"), .unchanged("持つ")]
        )
    }

    func test_should_give_up_on_texts_too_long_to_compare() {
        let longText = String(repeating: "word ", count: WordDiff.maximumTokenCount)

        XCTAssertNil(WordDiff.makeChanges(from: longText, to: longText + "end"))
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

    func test_should_list_no_changes_without_a_base_text() async {
        let model = await makeFinishedModel(changeBaseText: nil, answer: "i have")

        XCTAssertNil(model.changes)
    }

    func test_should_list_no_changes_while_streaming() {
        let model = ResultPanelModel(title: "Proofread", changeBaseText: "i has", actions: [])
        let controlled = AsyncThrowingStream<String, Error>.makeStream()

        model.start(stream: controlled.stream)

        XCTAssertNil(model.changes)
    }
}

@MainActor
final class AICommandChangeHighlightTests: XCTestCase {
    private func runCommand(_ command: AICommand, input: AICommandInput) -> LauncherViewModel {
        let viewModel = LauncherViewModel(sources: [])
        AICommandRunner(provider: FakeLLMProvider(chunks: []), copyText: { _ in }, languagePair: .japaneseEnglish)
            .run(command, input: input, in: viewModel)
        return viewModel
    }

    func test_should_compare_the_proofread_answer_with_the_typed_text() {
        let viewModel = runCommand(.proofreadEnglish, input: .typed("i has a pen"))

        XCTAssertEqual(viewModel.resultPanel?.changeBaseText, "i has a pen")
    }

    func test_should_not_compare_a_translation_with_its_source() {
        let viewModel = runCommand(.translate, input: .selection("おはよう"))

        XCTAssertNil(viewModel.resultPanel?.changeBaseText)
    }

    func test_should_keep_the_change_highlight_when_the_keyword_is_renamed() {
        XCTAssertTrue(AICommand.proofreadEnglish.replacingKeyword(with: "fix").highlightsChanges)
    }
}
