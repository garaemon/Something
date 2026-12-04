import Foundation

/// A language that the dictionary and the AI commands translate between.
enum TranslationLanguage: Equatable {
    case english
    case japanese

    var name: String {
        switch self {
        case .english: "English"
        case .japanese: "Japanese"
        }
    }

    /// The language to translate `word` into: English for a word with any
    /// Japanese script (kana or kanji), Japanese for anything else.
    static func targetLanguage(forWord word: String) -> TranslationLanguage {
        word.unicodeScalars.contains(where: isJapaneseScript) ? .english : .japanese
    }

    /// The language to translate a sentence or a paragraph into: English
    /// when Japanese script outweighs the letters of other scripts, such as
    /// Latin, Japanese otherwise.
    ///
    /// A whole text can mix scripts, such as an English sentence with a
    /// Japanese name, so the more common script wins instead of any kana or
    /// kanji.
    static func targetLanguage(forText text: String) -> TranslationLanguage {
        let japaneseCount = text.unicodeScalars.filter(isJapaneseScript).count
        let otherScriptLetterCount = text.unicodeScalars.filter {
            !isJapaneseScript($0) && $0.properties.isAlphabetic
        }.count
        let weightedJapaneseCount = japaneseCount * japaneseCharacterWeight
        return weightedJapaneseCount > otherScriptLetterCount ? .english : .japanese
    }

    /// The number of letters of another script that one kana or kanji counts
    /// as. A Japanese word takes fewer characters than its English
    /// translation, so an unweighted count favors English in a Japanese
    /// sentence with a few English terms.
    private static let japaneseCharacterWeight = 3

    private static let japaneseScriptRanges: [ClosedRange<UInt32>] = [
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

    private static func isJapaneseScript(_ scalar: Unicode.Scalar) -> Bool {
        japaneseScriptRanges.contains { $0.contains(scalar.value) }
    }
}
