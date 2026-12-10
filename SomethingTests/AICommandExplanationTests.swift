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

    // The result panel shows plain text, so Markdown emphasis and LaTeX
    // arrows such as `$\rightarrow$` would show as raw marks.
    func test_should_ask_for_plain_text_bullets_with_an_arrow() {
        XCTAssertTrue(makePrompt().contains("- \"<original wording>\" → \"<revised wording>\": <reason>"))
    }

    func test_should_forbid_markdown_and_latex() {
        XCTAssertTrue(makePrompt().contains("Do not use Markdown or LaTeX"))
    }
}

@MainActor
final class AICommandExplanationTests: XCTestCase {
    func test_should_not_offer_an_explanation_of_a_translation() {
        let actions = AICommand.translate.makeResultActions(for: .selection("おはよう"))

        XCTAssertFalse(actions.contains(.explainChanges))
    }

    private func runExplanation(provider: FakeLLMProvider, input: String = "i has a pen") async throws -> LauncherViewModel {
        let viewModel = LauncherViewModel(sources: [])
        AICommandRunner(provider: provider, copyText: { _ in }, languagePair: .japaneseEnglish)
            .run(.proofreadEnglish, input: .typed(input), in: viewModel)
        let answerPanel = try XCTUnwrap(viewModel.resultPanel)
        await answerPanel.waitUntilDone()
        let explainAction = try XCTUnwrap(
            answerPanel.actions.first { $0.title == AICommandResultAction.explainChanges.title })
        XCTAssertTrue(answerPanel.canPerform(explainAction))
        answerPanel.perform(explainAction)
        XCTAssertFalse(viewModel.resultPanel === answerPanel, "Explain Changes did not open its panel")
        return viewModel
    }

    func test_should_send_the_input_and_the_answer_to_explain() async throws {
        let provider = FakeLLMProvider(chunks: ["I have a pen."])

        _ = try await runExplanation(provider: provider)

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

    func test_should_not_ask_the_model_to_explain_an_unchanged_answer() async throws {
        let provider = FakeLLMProvider(chunks: ["I have a pen.\n"])

        _ = try await runExplanation(provider: provider, input: " I have a pen.")

        XCTAssertEqual(provider.prompts.count, 1)
    }

    func test_should_say_that_nothing_changed_for_an_unchanged_answer() async throws {
        let viewModel = try await runExplanation(provider: FakeLLMProvider(chunks: ["I have a pen."]), input: "I have a pen.")
        await viewModel.resultPanel?.waitUntilDone()

        XCTAssertEqual(viewModel.resultPanel?.state, .finished(AICommandRunner.noChangesMessage))
    }

    func test_should_copy_the_trimmed_explanation_on_return() async throws {
        var copiedTexts: [String] = []
        let viewModel = LauncherViewModel(sources: [])
        AICommandRunner(provider: FakeLLMProvider(chunks: ["- has -> have\n"]), copyText: { copiedTexts.append($0) }, languagePair: .japaneseEnglish)
            .run(.proofreadEnglish, input: .typed("i has a pen"), in: viewModel)
        let answerPanel = try XCTUnwrap(viewModel.resultPanel)
        await answerPanel.waitUntilDone()
        answerPanel.perform(try XCTUnwrap(answerPanel.actions.last))
        let explanationPanel = try XCTUnwrap(viewModel.resultPanel)
        await explanationPanel.waitUntilDone()

        explanationPanel.performDefaultAction()

        XCTAssertEqual(copiedTexts, ["- has -> have"])
    }

    func test_should_open_a_panel_titled_for_the_explanation() async throws {
        let viewModel = try await runExplanation(provider: FakeLLMProvider(chunks: ["I have a pen."]))

        XCTAssertEqual(viewModel.resultPanel?.title, "Explain Changes")
    }

    func test_should_quote_the_answer_above_the_explanation() async throws {
        let viewModel = try await runExplanation(provider: FakeLLMProvider(chunks: ["I have a pen.\n"]))

        XCTAssertEqual(viewModel.resultPanel?.sourceText, "I have a pen.")
    }
}
