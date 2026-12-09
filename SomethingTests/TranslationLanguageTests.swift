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

    func test_should_count_the_iteration_mark_as_japanese_script() {
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "々"), .english)
    }

    func test_should_count_kanji_outside_the_basic_plane_as_japanese_script() {
        XCTAssertEqual(TranslationLanguage.targetLanguage(forWord: "𠮟"), .english)
    }
}
