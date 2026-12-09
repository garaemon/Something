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
            readClipboardText: { PasteboardReader.readShareableText(from: .general) },
            runCommand: { [weak self] in self?.runAICommand($0, input: $1) }
        )
    }

    /// Opens the launcher and runs the command of `commandID` on the
    /// selection of the application in front. Without a selection, types the
    /// keyword of the command, so that the user can type the text instead or
    /// pick the row of the clipboard.
    /// An open launcher only comes to the front, because its selection is
    /// stale and its query belongs to the user.
    func runAICommandFromHotKey(_ commandID: AICommandID) {
        if let window, window.isVisible {
            openWindow()
            return
        }
        openWindow(capturingSelectionWith: captureSelectionWithCopyFallback)
        guard let launcherViewModel,
            let command = settings.aiCommands.first(where: { $0.id == commandID })
        else { return }
        let selectedText = launcherViewModel.capturedSelection.text ?? ""
        guard !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            launcherViewModel.query = command.keyword + " "
            return
        }
        runAICommand(command, input: .selection(selectedText))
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
