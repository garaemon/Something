import Cocoa

// The dictionary lookup, which asks the local language model of the settings.
extension AppDelegate {
    /// The dictionary row of a launcher that opened over `selectedText`.
    func makeDictionarySource(selectedText: String?) -> DictionarySource {
        DictionarySource(
            selectedText: selectedText,
            lookUp: { [weak self] in self?.lookUpInDictionary($0) },
            openURL: { NSWorkspace.shared.open($0) }
        )
    }

    /// Streams the dictionary entry of `word` into the result panel of the
    /// open launcher.
    func lookUpInDictionary(_ word: String) {
        guard let launcherViewModel else { return }
        let lookup = DictionaryLookup(
            provider: makeLLMProvider(),
            copyText: PasteboardWriter.copyText,
            openURL: { NSWorkspace.shared.open($0) }
        )
        lookup.show(word: word, in: launcherViewModel)
    }

    // Read on every lookup, so that a change in the settings applies to the
    // next one.
    private func makeLLMProvider() -> any LLMProvider {
        guard let baseURL = URL(string: settings.llmBaseURL), baseURL.scheme != nil else {
            return FailingLLMProvider(error: .invalidBaseURL(settings.llmBaseURL))
        }
        return LocalLLMProvider(baseURL: baseURL, modelName: settings.llmModelName)
    }
}
