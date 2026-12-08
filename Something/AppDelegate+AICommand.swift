import Cocoa
import os

// The AI commands, which ask the local language model of the settings.
extension AppDelegate {
    /// The AI command rows of `match` for a launcher that opened over
    /// `selectedText`.
    func makeAICommandSource(
        matching match: AICommandMatch,
        selectedText: String?
    ) -> AICommandSource {
        AICommandSource(
            commands: settings.aiCommands,
            match: match,
            selectedText: selectedText,
            runCommand: { [weak self] in self?.runAICommand($0, input: $1) }
        )
    }

    /// Streams the answer of `command` for `input` into the result panel of
    /// the open launcher.
    func runAICommand(_ command: AICommand, input: AICommandInput) {
        let logger = LLMLog.logger
        guard let launcherViewModel else {
            logger.error("AI command without an open launcher")
            return
        }
        let modelName = settings.llmModelName
        logger.info(
            "AI command \(command.keyword, privacy: .public), model \(modelName, privacy: .public)"
        )
        let runner = AICommandRunner(
            provider: makeNonThinkingLLMProvider(),
            copyText: PasteboardWriter.copyText,
            languagePair: settings.translationLanguagePair
        )
        runner.run(command, input: input, in: launcherViewModel)
    }
}
