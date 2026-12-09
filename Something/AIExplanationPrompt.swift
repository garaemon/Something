/// The prompt that asks a model why a revision changed a text, such as the
/// answer of Proofread English.
enum AIExplanationPrompt {
    /// A prompt that quotes `original` and `revised`, both trimmed, and asks
    /// for one bullet per change, explained in `language`.
    static func make(original: String, revised: String, language: TranslationLanguage) -> String {
        let trimmedOriginal = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedRevised = revised.trimmingCharacters(in: .whitespacesAndNewlines)
        return """
            You are a writing teacher. The text between the <revised> tags is a \
            revised version of the text between the <original> tags. For each \
            change, write one bullet that quotes the original wording and the \
            revised wording, then explains in \(language.name) why the change \
            improves the text, in one or two sentences. Skip the parts that did \
            not change.
            Answer with only the list: no preface and no summary.

            <original>
            \(trimmedOriginal)
            </original>

            <revised>
            \(trimmedRevised)
            </revised>
            """
    }
}
