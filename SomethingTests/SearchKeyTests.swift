import XCTest

@testable import Something

final class SearchKeyTests: XCTestCase {
    func test_should_contain_pattern_ignoring_case() {
        XCTAssertTrue(SearchKey("Visual Studio Code").contains(SearchKey("STUDIO")))
    }

    func test_should_not_contain_missing_pattern() {
        XCTAssertFalse(SearchKey("Safari").contains(SearchKey("mail")))
    }

    func test_should_not_contain_pattern_longer_than_name() {
        XCTAssertFalse(SearchKey("Mail").contains(SearchKey("Mailbox")))
    }

    func test_should_contain_empty_pattern() {
        XCTAssertTrue(SearchKey("Mail").contains(SearchKey("")))
    }

    func test_should_match_decomposed_name_with_precomposed_query() {
        // HFS+ stores file names decomposed: "が" as "か" plus a combining mark.
        let decomposedName = "Downloads/\u{304B}\u{3099}\u{3044}\u{3053}\u{3046}.pdf"

        XCTAssertTrue(SearchKey(decomposedName).contains(SearchKey("\u{304C}\u{3044}")))
    }

    func test_should_ignore_case_of_non_ascii_letters() {
        XCTAssertTrue(SearchKey("Ärger.txt").contains(SearchKey("ärg")))
    }

    func test_should_require_every_pattern() {
        let key = SearchKey("Visual Studio Code")

        XCTAssertTrue(key.containsAll(SearchKey.patterns(of: "code vis")))
        XCTAssertFalse(key.containsAll(SearchKey.patterns(of: "code basic")))
    }

    func test_should_split_patterns_on_whitespace() {
        XCTAssertEqual(SearchKey.patterns(of: "  a\tb  c "), ["a", "b", "c"].map(SearchKey.init))
    }

    func test_should_tell_prefix_from_inner_match() {
        let key = SearchKey("Activity Monitor")

        XCTAssertTrue(key.hasPrefix(SearchKey("act")))
        XCTAssertFalse(key.hasPrefix(SearchKey("mon")))
        XCTAssertFalse(key.hasPrefix(SearchKey("Activity Monitor 2")))
    }

    func test_index_should_rank_prefix_matches_first_and_sort_by_name() {
        let index = SearchIndex(
            ["Activity Monitor", "Mono", "Monitor Tool", "Money", "Mail"],
            name: { $0 }
        )

        XCTAssertEqual(
            index.filter(matching: "mon"),
            ["Money", "Monitor Tool", "Mono", "Activity Monitor"]
        )
    }

    func test_index_should_list_every_item_sorted_for_empty_query() {
        let index = SearchIndex(["App 10", "Safari", "App 2"], name: { $0 })

        XCTAssertEqual(index.filter(matching: " "), ["App 2", "App 10", "Safari"])
    }
}
