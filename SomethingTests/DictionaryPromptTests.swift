import XCTest

@testable import Something

final class DictionaryPromptTests: XCTestCase {
    func test_should_translate_an_english_word_into_japanese() {
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "serendipity"), .japanese)
    }

    func test_should_translate_hiragana_katakana_and_kanji_into_english() {
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "ありがとう"), .english)
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "コーヒー"), .english)
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "偶然"), .english)
    }

    func test_should_translate_a_mixed_word_with_japanese_script_into_english() {
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "Tシャツ"), .english)
    }

    func test_should_translate_a_word_with_latin_accents_into_japanese() {
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "café"), .japanese)
    }

    func test_should_ask_for_the_japanese_translation_of_an_english_word_first() {
        let prompt = DictionaryPrompt.make(word: "serendipity")

        XCTAssertTrue(prompt.contains("only the Japanese translation"))
        XCTAssertTrue(prompt.hasSuffix("Word: serendipity"))
    }

    func test_should_ask_for_the_english_translation_of_a_japanese_word() {
        let prompt = DictionaryPrompt.make(word: "偶然")

        XCTAssertTrue(prompt.contains("only the English translation"))
        XCTAssertTrue(prompt.hasSuffix("Word: 偶然"))
    }

    func test_should_fix_the_order_of_the_answer_in_the_prompt() throws {
        let prompt = DictionaryPrompt.make(word: "serendipity")

        let sections = [
            "1. On the first line",
            "2. The part of speech",
            "3. Two or three example sentences",
            "4. Similar words",
        ]
        let positions = try sections.map {
            try XCTUnwrap(prompt.range(of: $0)?.lowerBound, "missing \($0)")
        }
        XCTAssertEqual(positions, positions.sorted())
    }

    func test_should_extract_the_first_line_as_the_translation() {
        let answer = "セレンディピティ、思わぬ幸運\n名詞: 偶然に幸運を見つけること\n"

        XCTAssertEqual(DictionaryEntry.extractTranslation(from: answer), "セレンディピティ、思わぬ幸運")
    }

    func test_should_skip_blank_lines_before_the_translation() {
        XCTAssertEqual(DictionaryEntry.extractTranslation(from: "\n  \nchance\nnoun"), "chance")
    }

    func test_should_strip_markdown_and_numbering_from_the_translation() {
        XCTAssertEqual(DictionaryEntry.extractTranslation(from: "**偶然の幸運**\n"), "偶然の幸運")
        XCTAssertEqual(DictionaryEntry.extractTranslation(from: "# chance"), "chance")
        XCTAssertEqual(
            DictionaryEntry.extractTranslation(from: "1. coincidence\n2. noun"),
            "coincidence"
        )
    }

    func test_should_extract_nothing_from_an_empty_answer() {
        XCTAssertNil(DictionaryEntry.extractTranslation(from: " \n\n"))
    }
}
