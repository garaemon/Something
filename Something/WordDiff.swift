/// One piece of a comparison between an original text and its revision.
enum TextChange: Equatable {
    case unchanged(String)
    /// Text that the revision adds.
    case inserted(String)
    /// Text of the original that the revision drops.
    case removed(String)
}

/// Compares two texts word by word, so that the result panel can show what a
/// proofread answer changed.
enum WordDiff {
    /// The most tokens of each text that a comparison takes. The comparison
    /// fills a table of the two token counts multiplied, of 2 bytes a
    /// cell, 8 MB at this limit.
    static let maximumTokenCount = 2000

    /// The pieces that turn `original` into `revised`, with adjacent pieces of
    /// one kind joined, and the removed piece before the inserted one at each
    /// change. Nil when either text has more than `maximumTokenCount` tokens.
    ///
    /// A token is a word, a run of whitespace, a punctuation character, or a
    /// single kana or Chinese character, because Japanese and Chinese put no
    /// space between words.
    static func makeChanges(from original: String, to revised: String) -> [TextChange]? {
        let originalTokens = tokenize(original)
        let revisedTokens = tokenize(revised)
        guard originalTokens.count <= maximumTokenCount, revisedTokens.count <= maximumTokenCount
        else { return nil }
        let table = CommonSuffixTable(originalTokens: originalTokens, revisedTokens: revisedTokens)
        return joinAdjacentChanges(table.walkChanges())
    }

    private static func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []
        var currentWord = ""
        var currentWhitespace = ""
        for character in text {
            if character.isWhitespace {
                tokens.appendIfNotEmpty(&currentWord)
                currentWhitespace.append(character)
            } else if isWordCharacter(character) {
                tokens.appendIfNotEmpty(&currentWhitespace)
                currentWord.append(character)
            } else {
                tokens.appendIfNotEmpty(&currentWord)
                tokens.appendIfNotEmpty(&currentWhitespace)
                tokens.append(String(character))
            }
        }
        tokens.appendIfNotEmpty(&currentWord)
        tokens.appendIfNotEmpty(&currentWhitespace)
        return tokens
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        guard character.isLetter || character.isNumber else { return false }
        guard let firstScalar = character.unicodeScalars.first else { return false }
        return !WritingScript.kanaAndHan.contains(firstScalar)
    }

    private static func joinAdjacentChanges(_ changes: [TextChange]) -> [TextChange] {
        changes.reduce(into: []) { joinedChanges, change in
            guard let lastChange = joinedChanges.last,
                let joinedChange = lastChange.joining(change)
            else {
                joinedChanges.append(change)
                return
            }
            joinedChanges[joinedChanges.count - 1] = joinedChange
        }
    }
}

/// The lengths of the longest common subsequence of every pair of token
/// suffixes, which the walk follows from the start of both texts.
private struct CommonSuffixTable {
    let originalTokens: [String]
    let revisedTokens: [String]
    // UInt16 holds every length, because each side has at most
    // `WordDiff.maximumTokenCount` tokens.
    private let lengths: [UInt16]

    init(originalTokens: [String], revisedTokens: [String]) {
        self.originalTokens = originalTokens
        self.revisedTokens = revisedTokens
        let columnCount = revisedTokens.count + 1
        var lengths = [UInt16](repeating: 0, count: (originalTokens.count + 1) * columnCount)
        for originalIndex in originalTokens.indices.reversed() {
            for revisedIndex in revisedTokens.indices.reversed() {
                let cell = originalIndex * columnCount + revisedIndex
                lengths[cell] =
                    originalTokens[originalIndex] == revisedTokens[revisedIndex]
                    ? lengths[cell + columnCount + 1] + 1
                    : max(lengths[cell + columnCount], lengths[cell + 1])
            }
        }
        self.lengths = lengths
    }

    func walkChanges() -> [TextChange] {
        var changes: [TextChange] = []
        var originalIndex = 0
        var revisedIndex = 0
        while originalIndex < originalTokens.count || revisedIndex < revisedTokens.count {
            if originalIndex == originalTokens.count {
                changes.append(.inserted(revisedTokens[revisedIndex]))
                revisedIndex += 1
            } else if revisedIndex == revisedTokens.count {
                changes.append(.removed(originalTokens[originalIndex]))
                originalIndex += 1
            } else if originalTokens[originalIndex] == revisedTokens[revisedIndex] {
                changes.append(.unchanged(originalTokens[originalIndex]))
                originalIndex += 1
                revisedIndex += 1
            } else if keepsMoreByRemoving(originalIndex, revisedIndex) {
                changes.append(.removed(originalTokens[originalIndex]))
                originalIndex += 1
            } else {
                changes.append(.inserted(revisedTokens[revisedIndex]))
                revisedIndex += 1
            }
        }
        return changes
    }

    // Dropping the original token wins a tie, so that a removal comes before
    // the insertion that replaces it.
    private func keepsMoreByRemoving(_ originalIndex: Int, _ revisedIndex: Int) -> Bool {
        readCommonLength(originalIndex + 1, revisedIndex)
            >= readCommonLength(originalIndex, revisedIndex + 1)
    }

    private func readCommonLength(_ originalIndex: Int, _ revisedIndex: Int) -> UInt16 {
        lengths[originalIndex * (revisedTokens.count + 1) + revisedIndex]
    }
}

extension TextChange {
    /// One piece of `self` followed by `next` when both are of one kind.
    fileprivate func joining(_ next: TextChange) -> TextChange? {
        switch (self, next) {
        case (.unchanged(let first), .unchanged(let second)):
            return .unchanged(first + second)
        case (.inserted(let first), .inserted(let second)):
            return .inserted(first + second)
        case (.removed(let first), .removed(let second)):
            return .removed(first + second)
        default:
            return nil
        }
    }
}

extension Array where Element == String {
    fileprivate mutating func appendIfNotEmpty(_ text: inout String) {
        guard !text.isEmpty else { return }
        append(text)
        text = ""
    }
}
