import Foundation

/// Lists a dictionary lookup for a query that starts with the `d` prefix,
/// such as `d serendipity`, or for the captured selection when the query is
/// the prefix alone. Picking the row starts the lookup, so that typing never
/// sends a request to the language model.
struct DictionarySource: CandidateSource {
    /// The first word of the query that asks for a lookup, in any case.
    static let prefix = "d"

    let sourceID = CandidateSourceID("dictionary")
    /// The text that was selected before the launcher opened, if any.
    let selectedText: String?
    /// Opens the result panel with the answer for a word.
    let lookUp: (String) -> Void
    /// Opens a URL, such as the `dict://` URL of Dictionary.app.
    let openURL: (URL) -> Void

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        guard let typedWord = Self.extractWord(from: query) else { return [] }
        let isSelection = typedWord.isEmpty
        let selectedWord = selectedText.map(Self.collapseWhitespace) ?? ""
        let word = isSelection ? selectedWord : typedWord
        guard !word.isEmpty else { return [] }
        var actions = [LauncherAction(title: "Look Up", perform: { lookUp(word) })]
        if let dictionaryURL = DictionaryLookup.makeDictionaryAppURL(for: word) {
            actions.append(
                LauncherAction(
                    title: "Open in Dictionary",
                    perform: { openURL(dictionaryURL) }
                )
            )
        }
        let candidate = LauncherCandidate(
            id: LauncherCandidateID(sourceID: sourceID, item: word),
            name: isSelection ? "Look up selection: \(word)" : "Look up: \(word)",
            icon: .systemSymbol("character.book.closed"),
            kind: .dictionary,
            actions: actions
        )
        return [candidate]
    }

    /// The words after the prefix, with their whitespace collapsed, or an
    /// empty string for the prefix alone. Nil when the query does not start
    /// with the prefix.
    static func extractWord(from query: String) -> String? {
        let words = query.split(
            maxSplits: 1,
            omittingEmptySubsequences: true,
            whereSeparator: \.isWhitespace
        )
        guard let firstWord = words.first, firstWord.lowercased() == Self.prefix else { return nil }
        return words.count > 1 ? collapseWhitespace(String(words[1])) : ""
    }

    // A selection can span lines, which the row and the prompt read as one.
    private static func collapseWhitespace(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
