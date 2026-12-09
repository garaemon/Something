import SwiftUI

/// Renders the changes of a proofread answer as tracked changes for the result
/// panel.
enum ChangeHighlighter {
    // A removed line break would still break the line, struck through or not,
    // so the removed text shows a mark in its place.
    private static let removedLineBreakMark = "\u{21B5}"

    /// The answer with its insertions underlined on a green background and the
    /// removed text of the input struck through in red. The underline and the
    /// strikethrough tell them apart without color.
    static func makeHighlightedText(_ changes: [TextChange]) -> AttributedString {
        changes.reduce(into: AttributedString()) { highlightedText, change in
            switch change {
            case .unchanged(let text):
                highlightedText += AttributedString(text)
            case .inserted(let text):
                var insertedText = AttributedString(text)
                insertedText.backgroundColor = Color.green.opacity(0.3)
                insertedText.underlineStyle = .single
                highlightedText += insertedText
            case .removed(let text):
                var removedText = AttributedString(markLineBreaks(in: text))
                removedText.foregroundColor = Color.red
                removedText.strikethroughStyle = .single
                highlightedText += removedText
            }
        }
    }

    private static func markLineBreaks(in text: String) -> String {
        String(text.map { $0.isNewline ? Character(removedLineBreakMark) : $0 })
    }
}
