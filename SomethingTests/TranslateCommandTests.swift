import XCTest

@testable import Something

final class TranslateCommandTests: XCTestCase {
    private let translate = AICommand.translate

    func test_should_register_translate_as_a_built_in_command() {
        XCTAssertTrue(AICommand.builtInCommands.contains(.translate))
    }

    func test_should_translate_english_into_japanese() {
        let prompt = translate.promptTemplate.render(text: "Good morning", languagePair: .japaneseEnglish)

        XCTAssertTrue(prompt.contains("into Japanese"))
    }

    func test_should_translate_japanese_into_english() {
        let prompt = translate.promptTemplate.render(text: "おはようございます", languagePair: .japaneseEnglish)

        XCTAssertTrue(prompt.contains("into English"))
    }

    func test_should_not_name_a_language_outside_the_pair_in_the_prompt() throws {
        let pair = try XCTUnwrap(
            TranslationLanguagePair(nativeLanguage: .english, foreignLanguage: .german))

        let prompt = translate.promptTemplate.render(text: "Good morning", languagePair: pair)

        XCTAssertFalse(prompt.contains("Japanese"))
    }

    func test_should_put_the_text_into_the_translation_prompt() {
        let prompt = translate.promptTemplate.render(text: "Good morning", languagePair: .japaneseEnglish)

        XCTAssertTrue(prompt.contains("Good morning"))
    }

    func test_should_copy_a_translated_selection_by_default_then_paste() {
        XCTAssertEqual(translate.makeResultActions(for: .selection("Good morning")), [.copy, .paste])
    }

    func test_should_list_translate_for_the_text_after_the_keyword() {
        let source = AICommandSource(
            commands: AICommand.builtInCommands,
            match: .shortcut,
            selectedText: nil,
            readClipboardText: { nil },
            runCommand: { _, _ in }
        )

        XCTAssertEqual(
            source.makeCandidates(matching: "translate おはよう").map(\.name),
            ["Translate: おはよう"]
        )
    }

    func test_should_list_translate_for_the_selection() {
        let source = AICommandSource(
            commands: AICommand.builtInCommands,
            match: .title,
            selectedText: "おはよう",
            readClipboardText: { nil },
            runCommand: { _, _ in }
        )

        XCTAssertEqual(source.makeCandidates(matching: "trans").map(\.name), ["Translate: おはよう"])
    }
}
