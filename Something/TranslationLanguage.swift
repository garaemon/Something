import Foundation
import NaturalLanguage

/// A language that Translate offers in the settings. The raw value keys the
/// language in the saved settings. The dictionary uses only English and
/// Japanese, through `targetLanguage(forWord:)`.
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

    var script: WritingScript {
        switch self {
        case .japanese, .simplifiedChinese, .traditionalChinese: .kanaAndHan
        case .korean: .hangul
        case .russian: .cyrillic
        case .english, .french, .german, .spanish, .italian, .portuguese: .latin
        }
    }

    /// The language to translate `word` into: English for a word with any
    /// Japanese script (kana or kanji), Japanese for anything else.
    static func targetLanguage(forWord word: String) -> TranslationLanguage {
        word.unicodeScalars.contains(where: WritingScript.kanaAndHan.contains)
            ? .english : .japanese
    }
}
