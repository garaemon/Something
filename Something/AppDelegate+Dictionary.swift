import Cocoa
import os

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
        let logger = LLMLog.logger
        guard let launcherViewModel else {
            logger.error("Dictionary lookup without an open launcher")
            return
        }
        let baseURL = settings.llmBaseURL
        let modelName = settings.llmModelName
        logger.info("Dictionary lookup: \(word, privacy: .public)")
        logger.info("Base URL \(baseURL, privacy: .public), model \(modelName, privacy: .public)")
        let lookup = DictionaryLookup(
            provider: makeDictionaryLLMProvider(),
            copyText: PasteboardWriter.copyText,
            openURL: { NSWorkspace.shared.open($0) }
        )
        lookup.show(word: word, in: launcherViewModel)
    }

    /// The language model of the settings, read on every lookup so that a
    /// change applies to the next one. The model skips its thinking, because
    /// a dictionary entry needs no reasoning and the translation on the first
    /// line should appear at once.
    func makeDictionaryLLMProvider() -> any LLMProvider {
        guard let baseURL = URL(string: settings.llmBaseURL), baseURL.scheme != nil else {
            let baseURLText = settings.llmBaseURL
            LLMLog.logger.error("The base URL is not a URL: \(baseURLText, privacy: .public)")
            return FailingLLMProvider(error: .invalidBaseURL(baseURLText))
        }
        return LocalLLMProvider(
            baseURL: baseURL,
            modelName: settings.llmModelName,
            reasoningEffort: .disabled
        )
    }
}
