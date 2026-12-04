import XCTest

@testable import Something

final class AICommandTests: XCTestCase {
    private var proofread: AICommand {
        get throws {
            try XCTUnwrap(AICommand.builtInCommands.first { $0.keyword == "proofread" })
        }
    }

    func test_should_put_the_trimmed_text_in_place_of_the_placeholder() {
        let template = AIPromptTemplate(template: "Fix this:\n{text}\nThanks")

        XCTAssertEqual(template.render(text: "  i has a pen\n"), "Fix this:\ni has a pen\nThanks")
    }

    func test_should_list_proofread_english_as_a_built_in_command() throws {
        XCTAssertEqual(try proofread.title, "Proofread English")
    }

    func test_should_ask_for_only_the_improved_text() throws {
        let prompt = try proofread.promptTemplate.render(text: "i has a pen")

        XCTAssertTrue(prompt.contains("only the improved text"))
        XCTAssertTrue(prompt.contains("i has a pen"))
    }

    func test_should_paste_a_proofread_selection_by_default() throws {
        let actions = try proofread.makeResultActions(for: .selection("i has a pen"))

        XCTAssertEqual(actions.first, .paste)
    }

    func test_should_copy_proofread_typed_text_by_default() throws {
        let actions = try proofread.makeResultActions(for: .typed("i has a pen"))

        XCTAssertEqual(actions, [.copy, .paste])
    }

    func test_should_keep_the_whitespace_around_the_selection() {
        let pastedText = AICommandOutput.matchSurroundingWhitespace(
            of: "  i has a pen\n",
            answer: "\nI have a pen. \n"
        )

        XCTAssertEqual(pastedText, "  I have a pen.\n")
    }

    func test_should_return_the_trimmed_answer_for_a_selection_without_whitespace() {
        let pastedText = AICommandOutput.matchSurroundingWhitespace(
            of: "i has a pen",
            answer: "I have a pen.\n"
        )

        XCTAssertEqual(pastedText, "I have a pen.")
    }
}

@MainActor
final class AICommandSourceTests: XCTestCase {
    private struct RunRecord: Equatable {
        let keyword: String
        let input: AICommandInput
    }

    private func makeSource(
        selectedText: String? = nil,
        runCommand: @escaping (AICommand, AICommandInput) -> Void = { _, _ in }
    ) -> AICommandSource {
        AICommandSource(
            commands: AICommand.builtInCommands,
            selectedText: selectedText,
            runCommand: runCommand
        )
    }

    func test_should_list_nothing_for_an_empty_query() {
        XCTAssertTrue(makeSource(selectedText: "i has a pen").makeCandidates(matching: "").isEmpty)
    }

    func test_should_list_nothing_for_a_matching_query_without_a_selection() {
        XCTAssertTrue(makeSource().makeCandidates(matching: "proof").isEmpty)
    }

    func test_should_list_the_command_for_the_selection_when_the_title_matches() {
        let candidates = makeSource(selectedText: "i has a pen").makeCandidates(matching: "proof")

        XCTAssertEqual(candidates.map(\.name), ["Proofread English: i has a pen"])
    }

    func test_should_tag_the_row_as_an_ai_command() {
        let candidates = makeSource(selectedText: "i has a pen").makeCandidates(matching: "proof")

        XCTAssertEqual(candidates.map(\.kind), [.aiCommand])
    }

    func test_should_list_nothing_when_the_title_does_not_match() {
        let source = makeSource(selectedText: "i has a pen")

        XCTAssertTrue(source.makeCandidates(matching: "safari").isEmpty)
    }

    func test_should_show_a_long_selection_on_one_shortened_line() throws {
        let selection = "first line\n" + String(repeating: "word ", count: 30)
        let source = makeSource(selectedText: selection)

        let name = try XCTUnwrap(source.makeCandidates(matching: "proof").first?.name)

        XCTAssertFalse(name.contains("\n"))
        XCTAssertTrue(name.hasSuffix("…"))
    }

    func test_should_run_the_command_on_the_selection_as_selected() {
        var records: [RunRecord] = []
        let source = makeSource(
            selectedText: "i has a pen\n",
            runCommand: { records.append(RunRecord(keyword: $0.keyword, input: $1)) }
        )

        source.makeCandidates(matching: "proof").first?.defaultAction?.perform()

        XCTAssertEqual(records, [RunRecord(keyword: "proofread", input: .selection("i has a pen\n"))])
    }

    func test_should_run_the_command_on_the_text_after_the_keyword() {
        var records: [RunRecord] = []
        let source = makeSource(
            selectedText: "ignored",
            runCommand: { records.append(RunRecord(keyword: $0.keyword, input: $1)) }
        )

        let candidates = source.makeCandidates(matching: "Proofread  i has a pen")
        candidates.first?.defaultAction?.perform()

        XCTAssertEqual(records, [RunRecord(keyword: "proofread", input: .typed("i has a pen"))])
    }

    func test_should_not_run_the_command_while_listing() {
        var runCount = 0
        let source = makeSource(selectedText: "i has a pen", runCommand: { _, _ in runCount += 1 })

        _ = source.makeCandidates(matching: "proof")

        XCTAssertEqual(runCount, 0)
    }
}

@MainActor
final class AICommandRunnerTests: XCTestCase {
    private var proofread: AICommand {
        get throws {
            try XCTUnwrap(AICommand.builtInCommands.first { $0.keyword == "proofread" })
        }
    }

    func test_should_send_the_prompt_of_the_command() throws {
        let provider = FakeLLMProvider(chunks: [])
        let command = try proofread

        AICommandRunner(provider: provider, copyText: { _ in })
            .run(command, input: .selection("i has a pen"), in: LauncherViewModel(sources: []))

        XCTAssertEqual(provider.prompts, [command.promptTemplate.render(text: "i has a pen")])
    }

    func test_should_stream_the_answer_into_a_panel_titled_by_the_command() async throws {
        let viewModel = LauncherViewModel(sources: [])
        let runner = AICommandRunner(
            provider: FakeLLMProvider(chunks: ["I have ", "a pen."]),
            copyText: { _ in }
        )

        runner.run(try proofread, input: .selection("i has a pen"), in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()

        XCTAssertEqual(viewModel.resultPanel?.title, "Proofread English")
        XCTAssertEqual(viewModel.resultPanel?.state, .finished("I have a pen."))
    }

    func test_should_paste_the_answer_with_the_whitespace_of_the_selection() async throws {
        var pastedTexts: [String] = []
        let viewModel = LauncherViewModel(sources: [])
        viewModel.pasteText = { text, _ in pastedTexts.append(text) }
        let runner = AICommandRunner(
            provider: FakeLLMProvider(chunks: ["I have a pen.\n"]),
            copyText: { _ in }
        )

        runner.run(try proofread, input: .selection("i has a pen\n\n"), in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()
        _ = viewModel.resultPanel?.performDefaultAction()

        XCTAssertEqual(pastedTexts, ["I have a pen.\n\n"])
    }

    func test_should_copy_the_trimmed_answer_for_typed_text() async throws {
        var copiedTexts: [String] = []
        let viewModel = LauncherViewModel(sources: [])
        let runner = AICommandRunner(
            provider: FakeLLMProvider(chunks: ["I have a pen.\n"]),
            copyText: { copiedTexts.append($0) }
        )

        runner.run(try proofread, input: .typed("i has a pen"), in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()
        _ = viewModel.resultPanel?.performDefaultAction()

        XCTAssertEqual(copiedTexts, ["I have a pen."])
    }
}
