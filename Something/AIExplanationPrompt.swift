/// The prompt that asks a model why a revision changed a text, such as the
/// answer of Proofread English.
enum AIExplanationPrompt {
    /// A prompt that quotes `original` and `revised`, both trimmed, and asks
    /// for one plain-text bullet per change, explained in `language`.
    static func make(original: String, revised: String, language: TranslationLanguage) -> String {
        let trimmedOriginal = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedRevised = revised.trimmingCharacters(in: .whitespacesAndNewlines)
        // The result panel shows plain text, and models otherwise answer with
        // Markdown bullets and LaTeX arrows such as `$\rightarrow$`.
        return """
            You are a writing teacher. The text between the <revised> tags is a \
            revised version of the text between the <original> tags. For each \
            change, write one line in this form, with the reason in \
            \(language.name) in one or two sentences:
            - "<original wording>" → "<revised wording>": <reason>
            Skip the parts that did not change. Answer in plain text. \
            Do not use Markdown or LaTeX.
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
