import SwiftUI
import XCTest

@testable import Something

final class ChangeHighlighterTests: XCTestCase {
    func test_should_keep_the_text_of_the_other_pieces() {
        let changes: [TextChange] = [.unchanged("i "), .removed("has"), .inserted("have")]

        XCTAssertEqual(String(ChangeHighlighter.makeHighlightedText(changes).characters), "i hashave")
    }

    func test_should_strike_through_removed_text() throws {
        let text = ChangeHighlighter.makeHighlightedText([.removed("has")])

        let run = try XCTUnwrap(text.runs.first)
        XCTAssertEqual(run.strikethroughStyle, .single)
    }

    func test_should_underline_inserted_text() throws {
        let text = ChangeHighlighter.makeHighlightedText([.inserted("have")])

        let run = try XCTUnwrap(text.runs.first)
        XCTAssertEqual(run.underlineStyle, .single)
    }
}
