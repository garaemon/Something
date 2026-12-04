import XCTest

@testable import Something

final class KeywordQueryTests: XCTestCase {
    func test_should_extract_the_collapsed_text_after_the_keyword_in_any_case() {
        XCTAssertEqual(
            KeywordQuery.extractText(from: "Proofread  i   has a pen ", keyword: "proofread"),
            "i has a pen"
        )
    }

    func test_should_extract_an_empty_text_for_the_keyword_alone() {
        XCTAssertEqual(KeywordQuery.extractText(from: " d ", keyword: "d"), "")
    }

    func test_should_extract_nothing_for_another_first_word() {
        XCTAssertNil(KeywordQuery.extractText(from: "docs", keyword: "d"))
    }

    func test_should_collapse_line_breaks_and_runs_of_spaces() {
        XCTAssertEqual(" a\n\nb  c ".collapsingWhitespace(), "a b c")
    }
}
