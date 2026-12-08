import NaturalLanguage

/// Two different languages that Translate translates between: text in the
/// native language goes into the foreign language, and any other text goes
/// into the native language.
struct TranslationLanguagePair: Equatable {
    let nativeLanguage: TranslationLanguage
    let foreignLanguage: TranslationLanguage

    static let japaneseEnglish = TranslationLanguagePair(
        distinctNative: .japanese,
        foreign: .english
    )

    /// Nil when both languages are the same, because every text would then
    /// translate into the language it is already in.
    init?(nativeLanguage: TranslationLanguage, foreignLanguage: TranslationLanguage) {
        guard nativeLanguage != foreignLanguage else { return nil }
        self.init(distinctNative: nativeLanguage, foreign: foreignLanguage)
    }

    private init(distinctNative: TranslationLanguage, foreign: TranslationLanguage) {
        nativeLanguage = distinctNative
        foreignLanguage = foreign
    }

    /// The pair with `newLanguage` as the native language. Taking the
    /// foreign language swaps the two, so that the pair stays two languages.
    func replacingNativeLanguage(with newLanguage: TranslationLanguage) -> Self {
        let newForeignLanguage = newLanguage == foreignLanguage ? nativeLanguage : foreignLanguage
        return TranslationLanguagePair(distinctNative: newLanguage, foreign: newForeignLanguage)
    }

    /// The pair with `newLanguage` as the foreign language, swapping the two
    /// when it takes the native language.
    func replacingForeignLanguage(with newLanguage: TranslationLanguage) -> Self {
        let newNativeLanguage = newLanguage == nativeLanguage ? foreignLanguage : nativeLanguage
        return TranslationLanguagePair(distinctNative: newNativeLanguage, foreign: newLanguage)
    }

    /// The language to translate a sentence or a paragraph into. Text whose
    /// language is unclear, such as numbers alone, goes into the native one.
    func targetLanguage(forText text: String) -> TranslationLanguage {
        detectLanguage(of: text) == nativeLanguage ? foreignLanguage : nativeLanguage
    }

    // NLLanguageRecognizer reads a Japanese sentence with a few English terms,
    // such as "今日はmeetingで話した", as English, so Japanese against a language
    // of another script is told by counting the scripts instead.
    private func detectLanguage(of text: String) -> TranslationLanguage? {
        if let otherLanguage = findLanguageBesideJapanese(), !otherLanguage.sharesJapaneseScript {
            return TranslationLanguage.isMostlyJapanese(text) ? .japanese : otherLanguage
        }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [
            nativeLanguage.naturalLanguage, foreignLanguage.naturalLanguage,
        ]
        recognizer.processString(text)
        guard let dominantLanguage = recognizer.dominantLanguage else { return nil }
        return [nativeLanguage, foreignLanguage].first { $0.naturalLanguage == dominantLanguage }
    }

    private func findLanguageBesideJapanese() -> TranslationLanguage? {
        switch (nativeLanguage, foreignLanguage) {
        case (.japanese, let otherLanguage), (let otherLanguage, .japanese): otherLanguage
        default: nil
        }
    }
}
