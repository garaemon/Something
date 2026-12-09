/// The script that a translation language writes its letters in. Two
/// languages of different scripts are told apart by counting the letters of
/// each script.
enum WritingScript: Equatable {
    case latin
    case cyrillic
    case hangul
    /// Kana and the Chinese characters, which Japanese and Chinese share.
    case kanaAndHan

    /// True when `scalar` is a letter of the script.
    func contains(_ scalar: Unicode.Scalar) -> Bool {
        // The ranges also hold marks and punctuation, such as the katakana
        // middle dot, which would otherwise count as weighted letters.
        guard scalar.properties.isAlphabetic else { return false }
        switch self {
        case .latin:
            return Self.latinRanges.contains { $0.contains(scalar.value) }
        case .cyrillic:
            return Self.cyrillicRanges.contains { $0.contains(scalar.value) }
        case .hangul:
            return Self.hangulRanges.contains { $0.contains(scalar.value) }
        case .kanaAndHan:
            return Self.kanaAndHanRanges.contains { $0.contains(scalar.value) }
        }
    }

    /// The number of letters of `text` in the script, each counted as the
    /// weight of the script.
    func countWeightedLetters(in text: String) -> Int {
        text.unicodeScalars.filter(contains).count * letterWeight
    }

    // The weight that one letter counts as against one Latin letter. A word
    // in kana, Chinese characters, or Hangul takes fewer letters than in
    // English. A sentence in a non-Latin script often borrows English terms,
    // while an English sentence rarely borrows the other way, so Cyrillic
    // counts double too.
    private var letterWeight: Int {
        switch self {
        case .latin: 1
        case .cyrillic: 2
        case .hangul, .kanaAndHan: 3
        }
    }

    private static let latinRanges: [ClosedRange<UInt32>] = [
        0x0041...0x024F,  // Basic Latin letters to Latin Extended-B
        0x1E00...0x1EFF,  // Latin Extended Additional
    ]

    private static let cyrillicRanges: [ClosedRange<UInt32>] = [
        0x0400...0x052F  // Cyrillic and Cyrillic Supplement
    ]

    private static let hangulRanges: [ClosedRange<UInt32>] = [
        0x1100...0x11FF,  // Hangul Jamo
        0x3130...0x318F,  // Hangul Compatibility Jamo
        0xAC00...0xD7AF,  // Hangul Syllables
    ]

    private static let kanaAndHanRanges: [ClosedRange<UInt32>] = [
        0x3005...0x3007,  // Iteration mark, closing mark, and ideographic zero
        0x3040...0x309F,  // Hiragana
        0x30A0...0x30FF,  // Katakana
        0x31F0...0x31FF,  // Katakana phonetic extensions
        0x3400...0x4DBF,  // CJK unified ideographs extension A
        0x4E00...0x9FFF,  // CJK unified ideographs
        0xF900...0xFAFF,  // CJK compatibility ideographs
        0xFF66...0xFF9F,  // Halfwidth katakana
        0x20000...0x3134F,  // CJK unified ideographs extensions B to G
    ]
}
