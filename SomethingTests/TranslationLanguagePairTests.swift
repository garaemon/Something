import XCTest

@testable import Something

final class TranslationLanguagePairTests: XCTestCase {
    private let japaneseEnglish = TranslationLanguagePair.japaneseEnglish

    private func makePair(
        _ nativeLanguage: TranslationLanguage,
        _ foreignLanguage: TranslationLanguage
    ) throws -> TranslationLanguagePair {
        try XCTUnwrap(
            TranslationLanguagePair(nativeLanguage: nativeLanguage, foreignLanguage: foreignLanguage)
        )
    }

    func test_should_reject_a_pair_of_one_language() {
        XCTAssertNil(TranslationLanguagePair(nativeLanguage: .english, foreignLanguage: .english))
    }

    func test_should_translate_english_with_a_japanese_name_into_japanese() {
        let text = "I visited 東京 last week and met many friends there."

        XCTAssertEqual(japaneseEnglish.targetLanguage(forText: text), .japanese)
    }

    func test_should_translate_japanese_with_english_terms_into_english() {
        let text = "今日はGitHub Actionsのworkflowを直した"

        XCTAssertEqual(japaneseEnglish.targetLanguage(forText: text), .english)
    }

    func test_should_translate_text_without_letters_into_the_native_language() {
        XCTAssertEqual(japaneseEnglish.targetLanguage(forText: "123 + 456"), .japanese)
    }

    func test_should_translate_text_without_letters_into_a_native_language_besides_japanese()
        throws
    {
        let pair = try makePair(.english, .japanese)

        XCTAssertEqual(pair.targetLanguage(forText: "123 + 456"), .english)
    }

    func test_should_translate_text_in_the_native_language_into_the_foreign_language() throws {
        let pair = try makePair(.english, .french)

        XCTAssertEqual(pair.targetLanguage(forText: "Good morning, how are you today?"), .french)
    }

    func test_should_translate_text_in_the_foreign_language_into_the_native_language() throws {
        let pair = try makePair(.english, .french)

        XCTAssertEqual(
            pair.targetLanguage(forText: "Bonjour, comment allez-vous aujourd'hui ?"), .english)
    }

    func test_should_tell_japanese_from_korean_by_script() throws {
        let pair = try makePair(.korean, .japanese)

        XCTAssertEqual(pair.targetLanguage(forText: "今日はmeetingで話した"), .korean)
    }

    func test_should_read_chinese_with_english_terms_as_chinese() throws {
        let pair = try makePair(.simplifiedChinese, .english)

        XCTAssertEqual(pair.targetLanguage(forText: "我在meeting上讲了"), .english)
    }

    func test_should_read_korean_with_english_terms_as_korean() throws {
        let pair = try makePair(.korean, .english)

        XCTAssertEqual(
            pair.targetLanguage(forText: "오늘은 GitHub Actions의 workflow를 고쳤다"), .english)
    }

    func test_should_read_russian_with_english_terms_as_russian() throws {
        let pair = try makePair(.russian, .english)

        XCTAssertEqual(
            pair.targetLanguage(forText: "Сегодня я исправил workflow в GitHub Actions"), .english)
    }

    func test_should_read_english_with_a_russian_name_as_english() throws {
        let pair = try makePair(.russian, .english)

        XCTAssertEqual(
            pair.targetLanguage(forText: "I met Иван at the station yesterday."), .russian)
    }

    func test_should_not_count_japanese_punctuation_as_letters() throws {
        let pair = try makePair(.english, .japanese)

        XCTAssertEqual(pair.targetLanguage(forText: "ok・・・・"), .japanese)
    }

    func test_should_translate_text_in_a_third_script_into_the_native_language() {
        XCTAssertEqual(japaneseEnglish.targetLanguage(forText: "Привет, как дела?"), .japanese)
    }

    func test_should_tell_chinese_from_japanese_by_the_recognizer() throws {
        let pair = try makePair(.japanese, .simplifiedChinese)

        XCTAssertEqual(pair.targetLanguage(forText: "这是一个非常有用的测试。"), .japanese)
    }

    func test_should_swap_the_languages_when_the_native_language_takes_the_foreign_one() {
        let pair = japaneseEnglish.replacingNativeLanguage(with: .english)

        XCTAssertEqual(pair.foreignLanguage, .japanese)
    }

    func test_should_swap_the_languages_when_the_foreign_language_takes_the_native_one() {
        let pair = japaneseEnglish.replacingForeignLanguage(with: .japanese)

        XCTAssertEqual(pair.nativeLanguage, .english)
    }

    func test_should_keep_the_foreign_language_when_the_native_language_changes() {
        let pair = japaneseEnglish.replacingNativeLanguage(with: .german)

        XCTAssertEqual(pair.foreignLanguage, .english)
    }
}
