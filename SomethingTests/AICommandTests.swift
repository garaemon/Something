import XCTest

@testable import Something

final class AICommandTests: XCTestCase {
    private let proofread = AICommand.proofreadEnglish

    func test_should_register_proofread_english_as_a_built_in_command() {
        XCTAssertTrue(AICommand.builtInCommands.contains(.proofreadEnglish))
    }

    func test_should_keep_a_language_placeholder_typed_in_the_text() {
        let prompt = AIPromptTemplate(template: "{targetLanguage}: {text}")
            .render(text: "say {targetLanguage}", languagePair: .japaneseEnglish)

        XCTAssertEqual(prompt, "Japanese: say {targetLanguage}")
    }

    func test_should_name_the_target_language_of_the_language_pair() throws {
        let pair = try XCTUnwrap(
            TranslationLanguagePair(nativeLanguage: .english, foreignLanguage: .german))

        let prompt = AIPromptTemplate(template: "{targetLanguage}")
            .render(text: "Good morning, how are you today?", languagePair: pair)

        XCTAssertEqual(prompt, "German")
    }

    func test_should_put_the_trimmed_text_in_place_of_the_placeholder() {
        let template = AIPromptTemplate(template: "Fix this:\n{text}\nThanks")

        XCTAssertEqual(template.render(text: "  i has a pen\n", languagePair: .japaneseEnglish), "Fix this:\ni has a pen\nThanks")
    }

    func test_should_ask_for_only_the_improved_text() {
        let prompt = proofread.promptTemplate.render(text: "i has a pen", languagePair: .japaneseEnglish)

        XCTAssertTrue(prompt.contains("only the improved text"))
        XCTAssertTrue(prompt.contains("i has a pen"))
    }

    func test_should_copy_instead_of_paste_for_proofread_typed_text() {
        let actions = proofread.makeResultActions(for: .typed("i has a pen"))

        XCTAssertEqual(actions, [.copy, .explainChanges])
    }

    func test_should_paste_by_default_then_copy_and_explain_for_a_proofread_selection() {
        let actions = proofread.makeResultActions(for: .selection("i has a pen"))

        XCTAssertEqual(actions, [.paste, .copy, .explainChanges])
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
        match: AICommandMatch,
        selectedText: String? = nil,
        runCommand: @escaping (AICommand, AICommandInput) -> Void = { _, _ in }
    ) -> AICommandSource {
        AICommandSource(
            commands: AICommand.builtInCommands,
            match: match,
            selectedText: selectedText,
            readClipboardText: { nil },
            runCommand: runCommand
        )
    }

    func test_should_list_nothing_for_an_empty_query() {
        XCTAssertTrue(makeSource(match: .title, selectedText: "i has a pen").makeCandidates(matching: "").isEmpty)
    }

    func test_should_list_nothing_for_a_matching_query_without_a_selection() {
        XCTAssertTrue(makeSource(match: .title).makeCandidates(matching: "proof").isEmpty)
    }

    func test_should_list_the_command_for_the_selection_when_the_title_matches() {
        let candidates = makeSource(match: .title, selectedText: "i has a pen").makeCandidates(matching: "proof")

        XCTAssertEqual(candidates.map(\.name), ["Proofread English: i has a pen"])
    }

    func test_should_tag_the_row_as_an_ai_command() {
        let candidates = makeSource(match: .title, selectedText: "i has a pen").makeCandidates(matching: "proof")

        XCTAssertEqual(candidates.map(\.kind), [.aiCommand])
    }

    func test_should_list_nothing_when_the_title_does_not_match() {
        let source = makeSource(match: .title, selectedText: "i has a pen")

        XCTAssertTrue(source.makeCandidates(matching: "safari").isEmpty)
    }

    func test_should_show_a_long_selection_on_one_shortened_line() throws {
        let selection = "first line\n" + String(repeating: "word ", count: 30)
        let source = makeSource(match: .title, selectedText: selection)

        let name = try XCTUnwrap(source.makeCandidates(matching: "proof").first?.name)

        XCTAssertFalse(name.contains("\n"))
        XCTAssertTrue(name.hasSuffix("…"))
    }

    func test_should_run_the_command_on_the_selection_as_selected() {
        var records: [RunRecord] = []
        let source = makeSource(
            match: .title,
            selectedText: "i has a pen\n",
            runCommand: { records.append(RunRecord(keyword: $0.keyword, input: $1)) }
        )

        source.makeCandidates(matching: "proof").first?.defaultAction?.perform()

        XCTAssertEqual(records, [RunRecord(keyword: "proofread", input: .selection("i has a pen\n"))])
    }

    func test_should_run_the_command_on_the_text_after_the_keyword() {
        var records: [RunRecord] = []
        let source = makeSource(
            match: .shortcut,
            selectedText: "ignored",
            runCommand: { records.append(RunRecord(keyword: $0.keyword, input: $1)) }
        )

        let candidates = source.makeCandidates(matching: "Proofread  i has a pen")
        candidates.first?.defaultAction?.perform()

        XCTAssertEqual(records, [RunRecord(keyword: "proofread", input: .typed("i has a pen"))])
    }

    func test_should_narrow_to_the_selection_when_the_query_matches_the_title() {
        var records: [RunRecord] = []
        let source = makeSource(
            match: .title,
            selectedText: "i has a pen",
            runCommand: { records.append(RunRecord(keyword: $0.keyword, input: $1)) }
        )

        source.makeCandidates(matching: "proofread eng").first?.defaultAction?.perform()

        XCTAssertEqual(records, [RunRecord(keyword: "proofread", input: .selection("i has a pen"))])
    }

    func test_should_match_a_keyword_with_uppercase_letters() {
        let command = AICommand(
            id: .proofreadEnglish,
            keyword: "fixUp",
            title: "Fix",
            symbolName: "wand.and.stars",
            promptTemplate: AIPromptTemplate(template: "{text}"),
            selectionActions: [.paste],
            revisesInput: false
        )
        let source = AICommandSource(
            commands: [command],
            match: .shortcut,
            selectedText: nil,
            readClipboardText: { nil },
            runCommand: { _, _ in }
        )

        XCTAssertEqual(source.makeCandidates(matching: "fixup text").map(\.name), ["Fix: text"])
    }

    // SwiftUI keeps the old row when the identifier stays, so the row showed
    // "Proofread English: h" after typing "proofread has" past "proofread h".
    func test_should_give_the_row_a_new_identifier_when_the_typed_text_changes() {
        let source = makeSource(match: .shortcut)

        let earlierRowID = source.makeCandidates(matching: "proofread h").first?.id
        let laterRowID = source.makeCandidates(matching: "proofread has").first?.id

        XCTAssertNotEqual(earlierRowID, laterRowID)
    }

    func test_should_not_run_the_command_while_listing() {
        var runCount = 0
        let source = makeSource(match: .title, selectedText: "i has a pen", runCommand: { _, _ in runCount += 1 })

        _ = source.makeCandidates(matching: "proof")

        XCTAssertEqual(runCount, 0)
    }
}

@MainActor
final class AICommandRunnerTests: XCTestCase {
    private let proofread = AICommand.proofreadEnglish

    func test_should_send_the_prompt_of_the_command() {
        let provider = FakeLLMProvider(chunks: [])
        let command = proofread

        AICommandRunner(provider: provider, copyText: { _ in }, languagePair: .japaneseEnglish)
            .run(command, input: .selection("i has a pen"), in: LauncherViewModel(sources: []))

        XCTAssertEqual(provider.prompts, [command.promptTemplate.render(text: "i has a pen", languagePair: .japaneseEnglish)])
    }

    func test_should_render_the_prompt_with_the_language_pair_of_the_runner() throws {
        let provider = FakeLLMProvider(chunks: [])
        let pair = try XCTUnwrap(
            TranslationLanguagePair(nativeLanguage: .english, foreignLanguage: .german))
        let command = AICommand.translate.replacingPromptTemplate(
            with: AIPromptTemplate(template: "{targetLanguage}: {text}"))

        AICommandRunner(provider: provider, copyText: { _ in }, languagePair: pair)
            .run(command, input: .typed("Good morning"), in: LauncherViewModel(sources: []))

        XCTAssertEqual(provider.prompts, ["German: Good morning"])
    }

    func test_should_stream_the_answer_into_a_panel_titled_by_the_command() async {
        let viewModel = LauncherViewModel(sources: [])
        let runner = AICommandRunner(
            provider: FakeLLMProvider(chunks: ["I have ", "a pen."]),
            copyText: { _ in },
            languagePair: .japaneseEnglish
        )

        runner.run(proofread, input: .selection("i has a pen"), in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()

        XCTAssertEqual(viewModel.resultPanel?.title, "Proofread English")
        XCTAssertEqual(viewModel.resultPanel?.state, .finished("I have a pen."))
    }

    func test_should_paste_the_answer_with_the_whitespace_of_the_selection() async {
        var pastedTexts: [String] = []
        let viewModel = LauncherViewModel(sources: [])
        viewModel.pasteText = { text, _ in pastedTexts.append(text) }
        let runner = AICommandRunner(
            provider: FakeLLMProvider(chunks: ["I have a pen.\n"]),
            copyText: { _ in },
            languagePair: .japaneseEnglish
        )

        runner.run(proofread, input: .selection("i has a pen\n\n"), in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()
        _ = viewModel.resultPanel?.performDefaultAction()

        XCTAssertEqual(pastedTexts, ["I have a pen.\n\n"])
    }

    func test_should_show_the_trimmed_selection_above_the_answer() {
        let viewModel = LauncherViewModel(sources: [])
        let runner = AICommandRunner(
            provider: FakeLLMProvider(chunks: []), copyText: { _ in }, languagePair: .japaneseEnglish)

        runner.run(proofread, input: .selection("  i has a pen\n"), in: viewModel)

        XCTAssertEqual(viewModel.resultPanel?.sourceText, "i has a pen")
    }

    func test_should_not_repeat_typed_text_that_the_query_field_shows() {
        let viewModel = LauncherViewModel(sources: [])
        let runner = AICommandRunner(
            provider: FakeLLMProvider(chunks: []), copyText: { _ in }, languagePair: .japaneseEnglish)

        runner.run(proofread, input: .typed("i has a pen"), in: viewModel)

        XCTAssertNil(viewModel.resultPanel?.sourceText)
    }

    func test_should_replace_the_built_in_copy_of_the_panel() {
        let viewModel = LauncherViewModel(sources: [])
        let runner = AICommandRunner(
            provider: FakeLLMProvider(chunks: []), copyText: { _ in }, languagePair: .japaneseEnglish)

        runner.run(proofread, input: .selection("i has a pen"), in: viewModel)

        XCTAssertEqual(viewModel.resultPanel?.showsBuiltInCopy, false)
    }

    func test_should_copy_the_trimmed_answer_for_typed_text() async {
        var copiedTexts: [String] = []
        let viewModel = LauncherViewModel(sources: [])
        let runner = AICommandRunner(
            provider: FakeLLMProvider(chunks: ["I have a pen.\n"]),
            copyText: { copiedTexts.append($0) },
            languagePair: .japaneseEnglish
        )

        runner.run(proofread, input: .typed("i has a pen"), in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()
        _ = viewModel.resultPanel?.performDefaultAction()

        XCTAssertEqual(copiedTexts, ["I have a pen."])
    }
}

@MainActor
final class AICommandMatchTests: XCTestCase {
    private func makeSource(
        match: AICommandMatch,
        selectedText: String? = nil
    ) -> AICommandSource {
        AICommandSource(
            commands: [AICommand.proofreadEnglish.replacingKeyword(with: "i")],
            match: match,
            selectedText: selectedText,
            readClipboardText: { nil },
            runCommand: { _, _ in }
        )
    }

    func test_should_list_the_selection_for_the_shortcut_alone_as_a_shortcut_match() {
        let source = makeSource(match: .shortcut, selectedText: "i has a pen")

        XCTAssertEqual(
            source.makeCandidates(matching: "i").map(\.name),
            ["Proofread English: i has a pen"]
        )
    }

    func test_should_not_list_the_shortcut_alone_as_a_title_match() {
        let source = makeSource(match: .title, selectedText: "i has a pen")

        XCTAssertTrue(source.makeCandidates(matching: "i").isEmpty)
    }

    func test_should_not_list_the_text_after_the_shortcut_as_a_title_match() {
        let source = makeSource(match: .title)

        XCTAssertTrue(source.makeCandidates(matching: "i has a pen").isEmpty)
    }

    func test_should_not_list_a_title_match_as_a_shortcut_match() {
        let source = makeSource(match: .shortcut, selectedText: "i has a pen")

        XCTAssertTrue(source.makeCandidates(matching: "proof").isEmpty)
    }

    func test_should_give_the_shortcut_and_title_sources_different_identifiers() {
        XCTAssertNotEqual(
            makeSource(match: .shortcut).sourceID,
            makeSource(match: .title).sourceID
        )
    }

    func test_should_report_a_shortcut_that_overrides_the_dictionary_in_any_case() {
        let command = AICommand.translate.replacingKeyword(with: "D")

        XCTAssertTrue(AICommandSource.overridesDictionaryLookup(command))
    }

    func test_should_not_report_a_shortcut_other_than_the_dictionary_prefix() {
        XCTAssertFalse(AICommandSource.overridesDictionaryLookup(AICommand.translate))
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

    func test_should_keep_revising_the_input_when_the_keyword_is_renamed() {
        XCTAssertTrue(AICommand.proofreadEnglish.replacingKeyword(with: "fix").revisesInput)
    }
}
