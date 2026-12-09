import Foundation

/// One emoji that the launcher lists, with its CLDR names and keywords.
struct Emoji: Hashable {
    /// The emoji as it is pasted, with its variation selectors.
    let text: String
    /// The English CLDR name, such as "grinning face".
    let name: String
    /// The Japanese CLDR name, such as "にっこり笑う", or empty when CLDR has none.
    let japaneseName: String
    /// The English and Japanese CLDR keywords, such as "smile" and "笑顔".
    let keywords: [String]
}

/// Reads the emoji catalog that `ThirdParty/unicode-emoji/generate.py` writes.
enum EmojiCatalog {
    /// Parses the lines of `emoji.tsv`: the emoji, its English name, its
    /// Japanese name, and its keywords joined by " | ", separated by tabs.
    /// Skips a line without a name.
    static func parse(_ text: String) -> [Emoji] {
        text.split(whereSeparator: \.isNewline).compactMap(parseLine)
    }

    private enum Column: Int {
        case text, name, japaneseName, keywords
    }

    /// A missing trailing column reads as empty.
    private static func parseLine(_ line: Substring) -> Emoji? {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        func readField(_ column: Column) -> String {
            guard fields.indices.contains(column.rawValue) else { return "" }
            return String(fields[column.rawValue])
        }
        let emojiText = readField(.text)
        let name = readField(.name)
        guard !emojiText.isEmpty, !name.isEmpty else { return nil }
        return Emoji(
            text: emojiText,
            name: name,
            japaneseName: readField(.japaneseName),
            keywords: readField(.keywords).components(separatedBy: " | ").filter { !$0.isEmpty }
        )
    }

    /// The emoji of the `emoji.tsv` resource in `bundle`, or none when the
    /// resource is missing or unreadable.
    static func loadBundled(from bundle: Bundle = .main) -> [Emoji] {
        guard let url = bundle.url(forResource: "emoji", withExtension: "tsv") else {
            NSLog("Something: the emoji catalog is missing from the app bundle")
            return []
        }
        do {
            return parse(try String(contentsOf: url, encoding: .utf8))
        } catch {
            NSLog("Something: failed to read the emoji catalog: %@", error.localizedDescription)
            return []
        }
    }
}

/// Narrows the emoji by a query of English or Japanese words.
///
/// Builds the search keys once, so that a keystroke only compares bytes.
/// Hiragana and katakana match each other, so that "はーと" finds "ハート".
struct EmojiIndex {
    private struct Entry {
        let emoji: Emoji
        /// The English name and the Japanese name, each on its own.
        let nameKeys: [SearchKey]
        /// The English and Japanese names, each preceded by a space, so that
        /// a pattern preceded by a space matches the start of a name word.
        let namesKey: SearchKey
        /// The names and the keywords.
        let allKey: SearchKey
    }

    /// The catalog of the app bundle, loaded on first use. The app loads it
    /// on a background queue at launch, so that the first launcher open does
    /// not wait for it.
    static let bundled = EmojiIndex(EmojiCatalog.loadBundled())

    private let entries: [Entry]

    /// Keeps the order of `emojis`, which ranks the emoji within a tier.
    init(_ emojis: [Emoji]) {
        entries = emojis.map { emoji in
            let names = " \(emoji.name) \(emoji.japaneseName)"
            let keywords = emoji.keywords.joined(separator: " ")
            return Entry(
                emoji: emoji,
                nameKeys: [emoji.name, emoji.japaneseName].map { SearchKey(Self.foldingKana($0)) },
                namesKey: SearchKey(Self.foldingKana(names)),
                allKey: SearchKey(Self.foldingKana("\(names) \(keywords)"))
            )
        }
    }

    /// Returns at most `limit` emoji whose names or keywords contain every
    /// whitespace-separated pattern of `query`, ignoring case and kana.
    ///
    /// Emoji named exactly as the query come first, such as 🔥 for `fire`,
    /// then the emoji with a name word that starts with the first pattern,
    /// then the other emoji whose names match, then the emoji that match only
    /// through their keywords. Each group keeps the catalog order. An empty
    /// query returns the first emoji of the catalog.
    func search(_ query: String, limit: Int) -> [Emoji] {
        let words = Self.foldingKana(query).split(whereSeparator: \.isWhitespace)
        guard let firstWord = words.first else {
            return entries.prefix(limit).map(\.emoji)
        }
        let patterns = words.map { SearchKey(String($0)) }
        // A Japanese name has no spaces between its words, so the start of
        // a Japanese name is the only word start that this finds there.
        let wordStart = SearchKey(" \(firstWord)")
        let wholeQuery = SearchKey(words.joined(separator: " "))
        var exactMatches: [Emoji] = []
        var nameWordMatches: [Emoji] = []
        var nameMatches: [Emoji] = []
        var keywordMatches: [Emoji] = []
        for entry in entries where entry.allKey.containsAll(patterns) {
            if !entry.namesKey.containsAll(patterns) {
                keywordMatches.append(entry.emoji)
            } else if entry.nameKeys.contains(wholeQuery) {
                exactMatches.append(entry.emoji)
            } else if entry.namesKey.contains(wordStart) {
                nameWordMatches.append(entry.emoji)
            } else {
                nameMatches.append(entry.emoji)
            }
        }
        return Array((exactMatches + nameWordMatches + nameMatches + keywordMatches).prefix(limit))
    }

    /// `text` with its hiragana turned into the matching katakana.
    static func foldingKana(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            // U+3041 (ぁ) to U+3096 (ゖ) sit 0x60 below their katakana.
            let isHiragana = (0x3041...0x3096).contains(scalar.value)
            let folded = isHiragana ? Unicode.Scalar(scalar.value + 0x60) : nil
            scalars.append(folded ?? scalar)
        }
        return String(scalars)
    }
}
