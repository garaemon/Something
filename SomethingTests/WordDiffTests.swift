import XCTest

@testable import Something

final class WordDiffTests: XCTestCase {
    func test_should_keep_identical_texts_unchanged() {
        XCTAssertEqual(WordDiff.makeChanges(from: "I have a pen.", to: "I have a pen."), [.unchanged("I have a pen.")])
    }

    func test_should_mark_a_replaced_word_as_removed_then_inserted() {
        XCTAssertEqual(
            WordDiff.makeChanges(from: "i has a pen", to: "i have a pen"),
            [.unchanged("i "), .removed("has"), .inserted("have"), .unchanged(" a pen")]
        )
    }

    func test_should_mark_added_punctuation_alone() {
        XCTAssertEqual(
            WordDiff.makeChanges(from: "a pen", to: "a pen."),
            [.unchanged("a pen"), .inserted(".")]
        )
    }

    func test_should_mark_a_removed_word_with_its_space() {
        XCTAssertEqual(
            WordDiff.makeChanges(from: "a very big pen", to: "a big pen"),
            [.unchanged("a "), .removed("very "), .unchanged("big pen")]
        )
    }

    func test_should_insert_everything_into_an_empty_original() {
        XCTAssertEqual(WordDiff.makeChanges(from: "", to: "pen"), [.inserted("pen")])
    }

    func test_should_compare_japanese_by_character() {
        XCTAssertEqual(
            WordDiff.makeChanges(from: "ペンを持つ", to: "ペンが持つ"),
            [.unchanged("ペン"), .removed("を"), .inserted("が"), .unchanged("持つ")]
        )
    }

    // Each "a" and each space is one token.
    private func makeText(tokenCount: Int) -> String {
        (0..<tokenCount).map { $0.isMultiple(of: 2) ? "a" : " " }.joined()
    }

    func test_should_compare_texts_of_the_maximum_token_count() {
        let text = makeText(tokenCount: WordDiff.maximumTokenCount)

        XCTAssertNotNil(WordDiff.makeChanges(from: text, to: text))
    }

    func test_should_give_up_on_texts_over_the_maximum_token_count() {
        let text = makeText(tokenCount: WordDiff.maximumTokenCount + 1)

        XCTAssertNil(WordDiff.makeChanges(from: "a", to: text))
    }
}
