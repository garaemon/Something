import NaturalLanguage

/// Two different languages that Translate translates between. A text counts
/// as one of the two, even when it is in a third language: text read as the
/// native language goes into the foreign one, and the rest into the native one.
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

    // NLLanguageRecognizer reads a sentence with a few English terms, such as a
    // Japanese sentence about a "meeting", as English, so two languages of
    // different scripts are told apart by counting the letters of each script.
    private func detectLanguage(of text: String) -> TranslationLanguage? {
        guard text.unicodeScalars.contains(where: \.properties.isAlphabetic) else { return nil }
        guard nativeLanguage.script == foreignLanguage.script else {
            return detectLanguageByScript(of: text)
        }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [
            nativeLanguage.naturalLanguage, foreignLanguage.naturalLanguage,
        ]
        recognizer.processString(text)
        guard let dominantLanguage = recognizer.dominantLanguage else { return nil }
        return [nativeLanguage, foreignLanguage].first { $0.naturalLanguage == dominantLanguage }
    }

    // A text in a third script, or with the same weighted count for both
    // scripts, is read as neither language.
    private func detectLanguageByScript(of text: String) -> TranslationLanguage? {
        let nativeLetterCount = nativeLanguage.script.countWeightedLetters(in: text)
        let foreignLetterCount = foreignLanguage.script.countWeightedLetters(in: text)
        if nativeLetterCount > foreignLetterCount { return nativeLanguage }
        if foreignLetterCount > nativeLetterCount { return foreignLanguage }
        return nil
    }
}
