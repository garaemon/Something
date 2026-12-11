import Foundation

/// One reading of a query such as `10 km in miles`: the words before the
/// separator, the amount text, the unit that the amount is in, and the unit to
/// convert it to, all lowercased.
struct ConversionQuery: Equatable {
    /// The words before the separator, joined by single spaces, such as
    /// `10 km` or `5pm pst`.
    let sourceText: String
    /// The text before the source unit, such as `10` or `(2 + 3) * 2`.
    let amountText: String
    let sourceUnitName: String
    let targetUnitName: String

    private static let separatorWords: Set<String> = ["in", "to", "as"]

    /// Returns every reading of `query` as `<amount> <unit> (in|to|as) <unit>`,
    /// with the leftmost separator first.
    ///
    /// A query can have several readings, because `in` is also inches, as in
    /// `10 in in cm`. The caller keeps the first reading whose units it knows.
    static func makeReadings(of query: String) -> [ConversionQuery] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        return words.indices.dropFirst().dropLast()
            .filter { separatorWords.contains(words[$0]) }
            .map { separatorIndex in
                let sourceText = words[..<separatorIndex].joined(separator: " ")
                let unitStart = findUnitStart(in: sourceText)
                return ConversionQuery(
                    sourceText: sourceText,
                    amountText: sourceText[..<unitStart].trimmingCharacters(in: .whitespaces),
                    sourceUnitName: String(sourceText[unitStart...]),
                    targetUnitName: words[(separatorIndex + 1)...].joined(separator: " ")
                )
            }
    }

    // The unit starts at the first letter, so that `/` in `36 km/h` stays in
    // the unit while `/` in `10 / 4 km` stays in the amount.
    private static func findUnitStart(in text: String) -> String.Index {
        text.firstIndex { $0.isLetter || $0 == "\u{00B0}" } ?? text.endIndex
    }
}
