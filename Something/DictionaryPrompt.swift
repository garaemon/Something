import Foundation

/// The prompt of a dictionary lookup. The prompt fixes the order of the
/// answer, so that the translation comes first, unlike a dictionary listing
/// that ranks the Japanese-English entries low.
enum DictionaryPrompt {
    /// Asks for the translation on the first line, then the part of speech
    /// and a definition, examples, and similar words.
    static func make(word: String) -> String {
        let targetLanguage = TranslationLanguage.targetLanguage(forWord: word)
        return """
            You are an English-Japanese dictionary. Look up the word or phrase \
            below and answer in plain text, without Markdown.
            Write the answer in this order:
            1. On the first line, only the \(targetLanguage.name) translation of \
            the word, with no label and nothing else on the line.
            2. The part of speech and a short definition.
            3. Two or three example sentences, each with its translation.
            4. Similar words and how their nuance differs.
            Write the definition and the explanations in Japanese.

            Word: \(word)
            """
    }
}

/// Reads parts of a dictionary answer.
enum DictionaryEntry {
    /// The translation on the first non-empty line of `text`, without the
    /// Markdown emphasis, heading, or "1." numbering that a model may add
    /// despite the prompt. Nil when `text` has no such line.
    static func extractTranslation(from text: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline) {
            let translation = cleanTranslationLine(String(line))
            if !translation.isEmpty { return translation }
        }
        return nil
    }

    private static func cleanTranslationLine(_ line: String) -> String {
        var cleanedLine = line.trimmingCharacters(in: .whitespaces)
        for numbering in ["1. ", "1) "] where cleanedLine.hasPrefix(numbering) {
            cleanedLine.removeFirst(numbering.count)
        }
        let decorations = CharacterSet(charactersIn: "#*_`").union(.whitespaces)
        return cleanedLine.trimmingCharacters(in: decorations)
    }
}
