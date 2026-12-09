import XCTest

@testable import Something

final class AICommandCustomizationTests: XCTestCase {
    func test_should_accept_a_single_word_keyword() {
        XCTAssertEqual(AICommand.parseKeyword("eng"), "eng")
    }

    func test_should_trim_whitespace_around_the_keyword() {
        XCTAssertEqual(AICommand.parseKeyword("  trans \n"), "trans")
    }

    func test_should_reject_an_empty_keyword() {
        XCTAssertNil(AICommand.parseKeyword("   "))
    }

    func test_should_reject_a_keyword_with_several_words() {
        XCTAssertNil(AICommand.parseKeyword("to english"))
    }

    func test_should_accept_a_prompt_with_the_text_placeholder() {
        XCTAssertEqual(
            AIPromptTemplate.parse("Fix: {text}"),
            AIPromptTemplate(template: "Fix: {text}")
        )
    }

    func test_should_reject_a_prompt_without_the_text_placeholder() {
        XCTAssertNil(AIPromptTemplate.parse("Fix the text."))
    }

    func test_should_find_the_commands_that_share_a_keyword_in_any_case() {
        let commands = [
            AICommand.proofreadEnglish.replacingKeyword(with: "go"),
            AICommand.translate.replacingKeyword(with: "Go"),
        ]

        XCTAssertEqual(
            AICommand.findCommandsWithSharedKeywords(in: commands),
            [.proofreadEnglish, .translate]
        )
    }

    func test_should_find_no_shared_keywords_among_the_built_in_commands() {
        XCTAssertTrue(AICommand.findCommandsWithSharedKeywords(in: AICommand.builtInCommands).isEmpty)
    }

    func test_should_give_commands_with_the_same_keyword_different_row_identifiers() {
        let source = AICommandSource(
            commands: [
                AICommand.proofreadEnglish.replacingKeyword(with: "go"),
                AICommand.translate.replacingKeyword(with: "go"),
            ],
            match: .shortcut,
            selectedText: nil,
            readClipboardText: { nil },
            runCommand: { _, _ in }
        )

        let rowIDs = source.makeCandidates(matching: "go text").map(\.id)

        XCTAssertEqual(Set(rowIDs).count, 2)
    }

    func test_should_list_a_renamed_command_for_the_text_after_its_new_keyword() {
        let source = AICommandSource(
            commands: [AICommand.proofreadEnglish.replacingKeyword(with: "eng")],
            match: .shortcut,
            selectedText: nil,
            readClipboardText: { nil },
            runCommand: { _, _ in }
        )

        XCTAssertEqual(
            source.makeCandidates(matching: "eng i has a pen").map(\.name),
            ["Proofread English: i has a pen"]
        )
    }
}

@MainActor
final class AppSettingsAICommandCustomizationTests: XCTestCase {
    private func makeUserDefaults() -> UserDefaults {
        let suiteName = "AppSettingsAICommandCustomizationTests.\(UUID().uuidString)"
        let userDefaults = UserDefaults(suiteName: suiteName)!
        addTeardownBlock { userDefaults.removePersistentDomain(forName: suiteName) }
        return userDefaults
    }

    func test_should_use_the_built_in_keywords_when_nothing_is_saved() {
        let settings = AppSettings(userDefaults: makeUserDefaults())

        XCTAssertEqual(settings.aiCommands.map(\.keyword), ["proofread", "translate"])
    }

    func test_should_use_the_keyword_that_the_user_set() {
        let settings = AppSettings(userDefaults: makeUserDefaults())

        settings.aiCommandKeywords[.translate] = "trans"

        XCTAssertEqual(settings.aiCommands.map(\.keyword), ["proofread", "trans"])
    }

    func test_should_restore_a_saved_keyword() {
        let userDefaults = makeUserDefaults()
        AppSettings(userDefaults: userDefaults).aiCommandKeywords[.proofreadEnglish] = "eng"

        let restoredSettings = AppSettings(userDefaults: userDefaults)

        XCTAssertEqual(restoredSettings.aiCommands.map(\.keyword), ["eng", "translate"])
    }

    func test_should_fall_back_to_the_built_in_keyword_for_an_invalid_keyword() {
        let settings = AppSettings(userDefaults: makeUserDefaults())

        settings.aiCommandKeywords[.translate] = "two words"

        XCTAssertEqual(settings.aiCommands.map(\.keyword), ["proofread", "translate"])
    }

    func test_should_use_the_built_in_prompts_when_nothing_is_saved() {
        let settings = AppSettings(userDefaults: makeUserDefaults())

        XCTAssertEqual(
            settings.aiCommands.map(\.promptTemplate),
            AICommand.builtInCommands.map(\.promptTemplate)
        )
    }

    func test_should_use_the_prompt_that_the_user_set() {
        let settings = AppSettings(userDefaults: makeUserDefaults())

        settings.aiCommandPrompts[.translate] = "Translate: {text}"

        XCTAssertEqual(
            settings.aiCommands.last?.promptTemplate,
            AIPromptTemplate(template: "Translate: {text}")
        )
    }

    func test_should_restore_a_saved_prompt() {
        let userDefaults = makeUserDefaults()
        AppSettings(userDefaults: userDefaults).aiCommandPrompts[.proofreadEnglish] = "Fix: {text}"

        let restoredSettings = AppSettings(userDefaults: userDefaults)

        XCTAssertEqual(
            restoredSettings.aiCommands.first?.promptTemplate,
            AIPromptTemplate(template: "Fix: {text}")
        )
    }

    func test_should_fall_back_to_the_built_in_prompt_without_the_text_placeholder() {
        let settings = AppSettings(userDefaults: makeUserDefaults())

        settings.aiCommandPrompts[.translate] = "Translate it."

        XCTAssertEqual(settings.aiCommands.last?.promptTemplate, AICommand.translate.promptTemplate)
    }

    func test_should_forget_the_prompts_on_restore_defaults() {
        let settings = AppSettings(userDefaults: makeUserDefaults())
        settings.aiCommandPrompts[.translate] = "Translate: {text}"

        settings.resetToDefaults()

        XCTAssertTrue(settings.aiCommandPrompts.isEmpty)
    }

    func test_should_keep_a_keyword_equal_to_the_built_in_one_while_typing() {
        let settings = AppSettings(userDefaults: makeUserDefaults())

        settings.updateAICommandKeyword("translate", for: .translate)

        XCTAssertEqual(settings.aiCommandKeywords[.translate], "translate")
    }

    func test_should_not_save_an_empty_keyword() {
        let settings = AppSettings(userDefaults: makeUserDefaults())
        settings.aiCommandKeywords[.translate] = "trans"

        settings.updateAICommandKeyword("", for: .translate)

        XCTAssertNil(settings.aiCommandKeywords[.translate])
    }

    func test_should_save_a_keyword_that_differs_from_the_built_in_one() {
        let settings = AppSettings(userDefaults: makeUserDefaults())

        settings.updateAICommandKeyword("t", for: .translate)

        XCTAssertEqual(settings.aiCommandKeywords[.translate], "t")
    }

    func test_should_forget_the_keywords_on_restore_defaults() {
        let settings = AppSettings(userDefaults: makeUserDefaults())
        settings.aiCommandKeywords[.translate] = "trans"

        settings.resetToDefaults()

        XCTAssertTrue(settings.aiCommandKeywords.isEmpty)
    }
}
