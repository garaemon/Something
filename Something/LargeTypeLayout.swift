import AppKit

/// Picks the font size of the large type.
enum LargeTypeLayout {
    static let maximumFontSize = 200
    static let minimumFontSize = 14

    /// The font that both the measurement and the view use.
    static func makeFont(size: Int) -> NSFont {
        .systemFont(ofSize: CGFloat(size))
    }

    /// Returns the largest font size at which the wrapped `text` fits into
    /// `size` without a word that breaks across lines. Returns the minimum when
    /// no size fits.
    static func findFontSize(for text: String, fitting size: CGSize) -> Int {
        let words = splitIntoWords(text)
        var fittingSize = minimumFontSize
        var tooLargeSize = maximumFontSize + 1
        while tooLargeSize - fittingSize > 1 {
            let middleSize = (fittingSize + tooLargeSize) / 2
            if fits(text, words: words, fontSize: middleSize, into: size) {
                fittingSize = middleSize
            } else {
                tooLargeSize = middleSize
            }
        }
        return fittingSize
    }

    private static func fits(
        _ text: String,
        words: [String],
        fontSize: Int,
        into size: CGSize
    ) -> Bool {
        let attributes: [NSAttributedString.Key: Any] = [.font: makeFont(size: fontSize)]
        let textBounds = (text as NSString).boundingRect(
            with: CGSize(width: size.width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
        return textBounds.height <= size.height
            && words.allSatisfy {
                ($0 as NSString).size(withAttributes: attributes).width <= size.width
            }
    }

    // Splitting at whitespace would keep a Japanese sentence as one word.
    private static func splitIntoWords(_ text: String) -> [String] {
        var words: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { word, _, _, _ in
            if let word { words.append(word) }
        }
        return words
    }
}
