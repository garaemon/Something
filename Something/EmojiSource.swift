import Foundation

/// Lists the emoji whose names or keywords match the words after the `emoji`
/// keyword or the `:` prefix, such as `emoji heart`, `:heart`, or `:ハート`.
/// Picking a row pastes the emoji into the application that was in front.
struct EmojiSource: CandidateSource {
    /// The first word of the query that asks for emoji, in any case.
    static let keyword = "emoji"
    /// The short form of the keyword, written before the words without a
    /// space, as in Slack.
    static let prefix: Character = ":"
    /// The most rows that one query lists, so that a short pattern such as
    /// `a` does not push the web searches far down.
    static let candidateLimit = 50

    let sourceID = CandidateSourceID("emoji")
    let index: EmojiIndex
    /// Pastes the emoji into the application that was in front.
    let pasteEmoji: (String) -> Void
    /// Copies the emoji to the clipboard.
    let copyEmoji: (String) -> Void

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        guard let searchText = Self.extractSearchText(from: query) else { return [] }
        return index.search(searchText, limit: Self.candidateLimit).map(makeCandidate)
    }

    private func makeCandidate(for emoji: Emoji) -> LauncherCandidate {
        let text = emoji.text
        return LauncherCandidate(
            id: LauncherCandidateID(sourceID: sourceID, item: text),
            name: emoji.japaneseName.isEmpty
                ? emoji.name : "\(emoji.name) — \(emoji.japaneseName)",
            icon: .emoji(text),
            kind: .emoji,
            actions: [
                LauncherAction(title: "Paste", perform: { pasteEmoji(text) }),
                LauncherAction(title: "Copy", perform: { copyEmoji(text) }),
            ]
        )
    }

    /// The words after the keyword or the prefix, with their whitespace
    /// collapsed and a trailing `:` dropped, so that `:smile:` searches for
    /// `smile`. An empty string for the keyword or the prefix alone, and nil
    /// for any other query.
    static func extractSearchText(from query: String) -> String? {
        let trimmedQuery = query.drop(while: \.isWhitespace)
        let text: String
        if trimmedQuery.first == prefix {
            text = String(trimmedQuery.dropFirst()).collapsingWhitespace()
        } else if let keywordText = KeywordQuery.extractText(from: query, keyword: keyword) {
            text = keywordText
        } else {
            return nil
        }
        return text.hasSuffix(String(prefix)) ? String(text.dropLast()) : text
    }
}
