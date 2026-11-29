import Foundation

/// Asks a language model for the dictionary entry of a word and shows the
/// answer in the launcher's result panel.
///
/// The panel's first footer action, Copy Translation, is the default one:
/// Return runs it once the answer is complete. The panel's own Copy button
/// copies the whole entry, and Open in Dictionary shows Dictionary.app's entry
/// as a second opinion.
struct DictionaryLookup {
    let provider: any LLMProvider
    /// Puts text on the clipboard. Tests inject a recorder.
    let copyText: (String) -> Void
    /// Opens the `dict://` URL. Tests inject a recorder.
    let openURL: (URL) -> Void

    /// Sends the prompt for `word` and streams the answer into a result panel
    /// of `viewModel`.
    @MainActor
    func show(word: String, in viewModel: LauncherViewModel) {
        viewModel.showResult(
            title: "Dictionary: \(word)",
            stream: provider.streamCompletion(prompt: DictionaryPrompt.make(word: word)),
            actions: makeActions(word: word)
        )
    }

    /// The footer actions of the panel for `word`, Copy Translation first.
    func makeActions(word: String) -> [ResultAction] {
        let copyTranslation = ResultAction(
            title: "Copy Translation",
            perform: { copyText(DictionaryEntry.extractTranslation(from: $0) ?? $0) }
        )
        guard let dictionaryURL = Self.makeDictionaryAppURL(for: word) else {
            return [copyTranslation]
        }
        let openInDictionary = ResultAction(
            title: "Open in Dictionary",
            perform: { _ in openURL(dictionaryURL) }
        )
        return [copyTranslation, openInDictionary]
    }

    /// The URL that opens `word` in Dictionary.app, such as
    /// `dict://serendipity`. Every character outside the unreserved set of
    /// RFC 3986 is percent-encoded, so that a phrase or a Japanese word forms
    /// a valid URL.
    static func makeDictionaryAppURL(for word: String) -> URL? {
        let characters = unreservedCharacters
        guard let encodedWord = word.addingPercentEncoding(withAllowedCharacters: characters),
            !encodedWord.isEmpty
        else { return nil }
        return URL(string: "dict://\(encodedWord)")
    }

    private static let unreservedCharacters = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )
}
