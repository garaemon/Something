import XCTest

@testable import Something

final class TranslationLanguageTests: XCTestCase {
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

    func test_should_translate_english_with_a_japanese_name_into_japanese() {
        let text = "I visited 東京 last week and met many friends there."

        XCTAssertEqual(TranslationLanguage.targetLanguage(forText: text), .japanese)
    }

    func test_should_translate_japanese_with_english_terms_into_english() {
        let text = "今日はGitHub Actionsのworkflowを直した"

        XCTAssertEqual(TranslationLanguage.targetLanguage(forText: text), .english)
    }

    func test_should_translate_text_without_letters_into_japanese() {
        XCTAssertEqual(TranslationLanguage.targetLanguage(forText: "123 + 456"), .japanese)
    }

    func test_should_count_the_iteration_mark_as_japanese_script() {
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "々"), .english)
    }

    func test_should_count_kanji_outside_the_basic_plane_as_japanese_script() {
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "𠮟"), .english)
    }
}
