import Foundation

/// A name or a query pattern in the form that the launcher compares: lowercased,
/// precomposed (NFC), and stored as UTF-8 bytes.
///
/// The launcher narrows thousands of names on every keystroke. Comparing
/// `String`s walks grapheme clusters, which is slow, so the names keep a key
/// built once and each keystroke only searches bytes. Precomposing both sides
/// keeps a file name stored decomposed, as HFS+ stores it, matching a typed
/// query, which is precomposed.
struct SearchKey: Hashable {
    let bytes: [UInt8]

    init(_ text: String) {
        bytes = Array(text.lowercased().precomposedStringWithCanonicalMapping.utf8)
    }

    /// Returns the keys of the whitespace-separated patterns of `query`.
    static func patterns(of query: String) -> [SearchKey] {
        query.split(whereSeparator: \.isWhitespace).map { SearchKey(String($0)) }
    }

    /// Returns whether this key holds `pattern` anywhere.
    func contains(_ pattern: SearchKey) -> Bool {
        guard !pattern.bytes.isEmpty else { return true }
        guard pattern.bytes.count <= bytes.count else { return false }
        // memmem is optimized C, so the search stays fast in Debug builds too.
        return bytes.withUnsafeBytes { haystack in
            pattern.bytes.withUnsafeBytes { needle in
                memmem(haystack.baseAddress, haystack.count, needle.baseAddress, needle.count)
                    != nil
            }
        }
    }

    /// Returns whether this key holds every pattern of `patterns`.
    func containsAll(_ patterns: [SearchKey]) -> Bool {
        patterns.allSatisfy { contains($0) }
    }

    /// Returns whether this key starts with `pattern`.
    func hasPrefix(_ pattern: SearchKey) -> Bool {
        guard !pattern.bytes.isEmpty else { return true }
        guard pattern.bytes.count <= bytes.count else { return false }
        return bytes.withUnsafeBytes { name in
            pattern.bytes.withUnsafeBytes { prefix in
                memcmp(name.baseAddress, prefix.baseAddress, prefix.count) == 0
            }
        }
    }
}

/// Narrows a fixed list of items by a query in the style of Emacs anything.el,
/// as `ApplicationMatcher.filterItems` does.
///
/// Sorts the items by name and builds their search keys once, so that each
/// keystroke only compares bytes, instead of lowercasing and sorting every
/// name again.
struct SearchIndex<Item> {
    private struct Entry {
        let item: Item
        let key: SearchKey
    }

    private let entries: [Entry]

    init(_ items: [Item], name: (Item) -> String) {
        let namedItems = items.map { (item: $0, name: name($0)) }
        entries = ApplicationMatcher.sortByName(namedItems, name: { $0.name }).map {
            Entry(item: $0.item, key: SearchKey($0.name))
        }
    }

    /// Returns the items whose names contain every whitespace-separated
    /// pattern in `query`, ignoring case. Names that start with the first
    /// pattern come first, and each group is ordered by name. An empty query
    /// returns every item.
    func filter(matching query: String) -> [Item] {
        let patterns = SearchKey.patterns(of: query)
        guard let firstPattern = patterns.first else { return entries.map(\.item) }
        var prefixMatches: [Item] = []
        var otherMatches: [Item] = []
        for entry in entries where entry.key.containsAll(patterns) {
            if entry.key.hasPrefix(firstPattern) {
                prefixMatches.append(entry.item)
            } else {
                otherMatches.append(entry.item)
            }
        }
        return prefixMatches + otherMatches
    }
}
