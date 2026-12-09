import Foundation

/// Sends the prompt of an AI command to a language model and streams the
/// answer into the launcher's result panel.
struct AICommandRunner {
    let provider: any LLMProvider
    /// Puts text on the clipboard. Tests inject a recorder.
    let copyText: (String) -> Void
    /// The languages that `{targetLanguage}` of the prompt picks from.
    let languagePair: TranslationLanguagePair

    /// Opens a result panel of `viewModel` titled by `command`, with the
    /// answer for `input` and the footer actions of the command.
    @MainActor
    func run(_ command: AICommand, input: AICommandInput, in viewModel: LauncherViewModel) {
        let prompt = command.promptTemplate.render(text: input.text, languagePair: languagePair)
        let actions = command.makeResultActions(for: input).map {
            makeResultAction($0, input: input, viewModel: viewModel)
        }
        viewModel.showResult(
            title: command.title,
            sourceText: input.panelSourceText,
            changeBaseText: command.revisesInput ? input.text : nil,
            stream: provider.streamCompletion(prompt: prompt),
            actions: actions
        )
    }

    @MainActor
    private func makeResultAction(
        _ action: AICommandResultAction,
        input: AICommandInput,
        viewModel: LauncherViewModel
    ) -> ResultAction {
        switch action {
        case .paste:
            let pasteAction = viewModel.makePasteAction()
            return ResultAction(
                title: action.title,
                perform: {
                    pasteAction.perform(
                        AICommandOutput.matchSurroundingWhitespace(of: input.text, answer: $0)
                    )
                }
            )
        case .copy:
            return ResultAction(
                title: action.title,
                replacesBuiltInCopy: true,
                perform: { copyText($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            )
        case .explainChanges:
            // The view model owns the panel, which owns this action, so a
            // strong reference would keep all three alive in a cycle.
            return ResultAction(
                title: action.title,
                requiresFinishedText: true,
                perform: { [weak viewModel] answer in
                    guard let viewModel else { return }
                    explainChanges(of: input, answer: answer, in: viewModel)
                }
            )
        }
    }

    /// Replaces the panel of the answer with one that streams why `answer`
    /// changed the text of `input`, in the native language of the settings.
    @MainActor
    private func explainChanges(
        of input: AICommandInput,
        answer: String,
        in viewModel: LauncherViewModel
    ) {
        let prompt = AIExplanationPrompt.make(
            original: input.text,
            revised: answer,
            language: languagePair.nativeLanguage
        )
        viewModel.showResult(
            title: AICommandResultAction.explainChanges.title,
            sourceText: answer.trimmingCharacters(in: .whitespacesAndNewlines),
            stream: provider.streamCompletion(prompt: prompt),
            actions: []
        )
    }
}
