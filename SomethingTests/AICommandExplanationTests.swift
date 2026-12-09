import XCTest

@testable import Something

final class AIExplanationPromptTests: XCTestCase {
    private func makePrompt() -> String {
        AIExplanationPrompt.make(original: " i has a pen\n", revised: "I have a pen.\n", language: .japanese)
    }

    func test_should_quote_the_trimmed_original() {
        XCTAssertTrue(makePrompt().contains("<original>\ni has a pen\n</original>"))
    }

    func test_should_quote_the_trimmed_revision() {
        XCTAssertTrue(makePrompt().contains("<revised>\nI have a pen.\n</revised>"))
    }

    func test_should_ask_for_the_explanation_in_the_language() {
        XCTAssertTrue(makePrompt().contains("in Japanese"))
    }
}

@MainActor
final class AICommandExplanationTests: XCTestCase {
    func test_should_not_offer_an_explanation_of_a_translation() {
        let actions = AICommand.translate.makeResultActions(for: .selection("おはよう"))

        XCTAssertFalse(actions.contains(.explainChanges))
    }

    private func runExplanation(provider: FakeLLMProvider, input: String = "i has a pen") async -> LauncherViewModel {
        let viewModel = LauncherViewModel(sources: [])
        AICommandRunner(provider: provider, copyText: { _ in }, languagePair: .japaneseEnglish)
            .run(.proofreadEnglish, input: .typed(input), in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()
        let explainAction = viewModel.resultPanel?.actions.first { $0.title == AICommandResultAction.explainChanges.title }
        explainAction.map { viewModel.resultPanel?.perform($0) }
        return viewModel
    }

    func test_should_send_the_input_and_the_answer_to_explain() async {
        let provider = FakeLLMProvider(chunks: ["I have a pen."])

        _ = await runExplanation(provider: provider)

        XCTAssertEqual(
            provider.prompts.last,
            AIExplanationPrompt.make(original: "i has a pen", revised: "I have a pen.", language: .japanese)
        )
    }

    func test_should_mark_the_explanation_as_requiring_the_finished_answer() {
        let runner = AICommandRunner(provider: FakeLLMProvider(chunks: []), copyText: { _ in }, languagePair: .japaneseEnglish)
        let viewModel = LauncherViewModel(sources: [])
        runner.run(.proofreadEnglish, input: .typed("i has a pen"), in: viewModel)

        let explainAction = viewModel.resultPanel?.actions.first { $0.title == AICommandResultAction.explainChanges.title }

        XCTAssertEqual(explainAction?.requiresFinishedText, true)
    }

    func test_should_not_ask_the_model_to_explain_an_unchanged_answer() async {
        let provider = FakeLLMProvider(chunks: ["I have a pen.\n"])

        _ = await runExplanation(provider: provider, input: " I have a pen.")

        XCTAssertEqual(provider.prompts.count, 1)
    }

    func test_should_say_that_nothing_changed_for_an_unchanged_answer() async {
        let viewModel = await runExplanation(provider: FakeLLMProvider(chunks: ["I have a pen."]), input: "I have a pen.")
        await viewModel.resultPanel?.waitUntilDone()

        XCTAssertEqual(viewModel.resultPanel?.state, .finished(AICommandRunner.noChangesMessage))
    }

    func test_should_open_a_panel_titled_for_the_explanation() async {
        let viewModel = await runExplanation(provider: FakeLLMProvider(chunks: ["I have a pen."]))

        XCTAssertEqual(viewModel.resultPanel?.title, "Explain Changes")
    }

    func test_should_quote_the_answer_above_the_explanation() async {
        let viewModel = await runExplanation(provider: FakeLLMProvider(chunks: ["I have a pen.\n"]))

        XCTAssertEqual(viewModel.resultPanel?.sourceText, "I have a pen.")
    }
}
