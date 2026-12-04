import Foundation

/// Reads a launcher query that starts with a command keyword, such as
/// `d serendipity` or `proofread i has a pen`.
enum KeywordQuery {
    /// The words after `keyword`, with their whitespace collapsed, when the
    /// first query word equals `keyword` in any case. An empty string for the
    /// keyword alone, and nil when the query starts with another word.
    static func extractText(from query: String, keyword: String) -> String? {
        let words = query.split(
            maxSplits: 1,
            omittingEmptySubsequences: true,
            whereSeparator: \.isWhitespace
        )
        guard let firstWord = words.first, firstWord.lowercased() == keyword.lowercased() else {
            return nil
        }
        return words.count > 1 ? String(words[1]).collapsingWhitespace() : ""
    }
}

extension String {
    /// The words of the string joined by one space each, so that text that
    /// spans lines fits on one launcher row.
    func collapsingWhitespace() -> String {
        split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
