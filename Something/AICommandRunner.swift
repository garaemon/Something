import Foundation

/// Sends the prompt of an AI command to a language model and streams the
/// answer into the launcher's result panel.
struct AICommandRunner {
    let provider: any LLMProvider
    /// Puts text on the clipboard. Tests inject a recorder.
    let copyText: (String) -> Void
    /// The languages that `{targetLanguage}` of the prompt picks from.
    let languagePair: TranslationLanguagePair

    init(
        provider: any LLMProvider,
        copyText: @escaping (String) -> Void,
        languagePair: TranslationLanguagePair = .japaneseEnglish
    ) {
        self.provider = provider
        self.copyText = copyText
        self.languagePair = languagePair
    }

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
        }
    }
}
