import XCTest

@testable import Something

final class TranslateCommandTests: XCTestCase {
    private let translate = AICommand.translate

    func test_should_register_translate_as_a_built_in_command() {
        XCTAssertTrue(AICommand.builtInCommands.contains(.translate))
    }

    func test_should_translate_english_into_japanese() {
        let prompt = translate.promptTemplate.render(text: "Good morning")

        XCTAssertTrue(prompt.contains("into Japanese"))
    }

    func test_should_translate_japanese_into_english() {
        let prompt = translate.promptTemplate.render(text: "おはようございます")

        XCTAssertTrue(prompt.contains("into English"))
    }

    func test_should_put_the_text_into_the_translation_prompt() {
        let prompt = translate.promptTemplate.render(text: "Good morning")

        XCTAssertTrue(prompt.contains("Good morning"))
    }

    func test_should_keep_a_language_placeholder_typed_in_the_text() {
        let prompt = AIPromptTemplate(template: "{targetLanguage}: {text}")
            .render(text: "say {targetLanguage}")

        XCTAssertEqual(prompt, "Japanese: say {targetLanguage}")
    }

    func test_should_copy_a_translated_selection_by_default_then_paste() {
        XCTAssertEqual(translate.makeResultActions(for: .selection("Good morning")), [.copy, .paste])
    }

    func test_should_list_translate_for_the_selection() {
        let source = AICommandSource(
            commands: AICommand.builtInCommands,
            selectedText: "おはよう",
            runCommand: { _, _ in }
        )

        XCTAssertEqual(source.makeCandidates(matching: "trans").map(\.name), ["Translate: おはよう"])
    }
}
