import Foundation
import NaturalLanguage

/// A language that the dictionary and the AI commands translate between. The
/// raw value keys the language in the saved settings.
enum TranslationLanguage: String, CaseIterable {
    case english
    case japanese
    case simplifiedChinese
    case traditionalChinese
    case korean
    case french
    case german
    case spanish
    case italian
    case portuguese
    case russian

    /// The English name, which the prompt and the settings window show.
    var name: String {
        switch self {
        case .english: "English"
        case .japanese: "Japanese"
        case .simplifiedChinese: "Simplified Chinese"
        case .traditionalChinese: "Traditional Chinese"
        case .korean: "Korean"
        case .french: "French"
        case .german: "German"
        case .spanish: "Spanish"
        case .italian: "Italian"
        case .portuguese: "Portuguese"
        case .russian: "Russian"
        }
    }

    var naturalLanguage: NLLanguage {
        switch self {
        case .english: .english
        case .japanese: .japanese
        case .simplifiedChinese: .simplifiedChinese
        case .traditionalChinese: .traditionalChinese
        case .korean: .korean
        case .french: .french
        case .german: .german
        case .spanish: .spanish
        case .italian: .italian
        case .portuguese: .portuguese
        case .russian: .russian
        }
    }

    /// True for a language written with the Chinese characters that
    /// Japanese shares, so that the script alone cannot tell it from Japanese.
    var sharesJapaneseScript: Bool {
        switch self {
        case .japanese, .simplifiedChinese, .traditionalChinese: true
        case .english, .korean, .french, .german, .spanish, .italian, .portuguese, .russian: false
        }
    }

    /// The language to translate `word` into: English for a word with any
    /// Japanese script (kana or kanji), Japanese for anything else.
    static func targetLanguage(forWord word: String) -> TranslationLanguage {
        word.unicodeScalars.contains(where: isJapaneseScript) ? .english : .japanese
    }

    /// True when Japanese script outweighs the letters of other scripts,
    /// such as Latin, in a sentence or a paragraph.
    ///
    /// A whole text can mix scripts, such as an English sentence with a
    /// Japanese name, so the more common script wins instead of any kana or
    /// kanji.
    static func isMostlyJapanese(_ text: String) -> Bool {
        let japaneseCount = text.unicodeScalars.filter(isJapaneseScript).count
        let otherScriptLetterCount = text.unicodeScalars.filter {
            !isJapaneseScript($0) && $0.properties.isAlphabetic
        }.count
        return japaneseCount * japaneseCharacterWeight > otherScriptLetterCount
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
