import Foundation

/// The text that an AI command works on, and where the text came from.
enum AICommandInput: Equatable {
    /// The text selected in the application that was in front before the
    /// launcher opened, with its whitespace as selected.
    case selection(String)
    /// The text typed after the command keyword in the launcher.
    case typed(String)

    var text: String {
        switch self {
        case .selection(let text), .typed(let text):
            return text
        }
    }
}

/// A footer button of the result panel of an AI command.
enum AICommandResultAction: Equatable {
    /// Replaces the captured selection with the answer.
    case paste
    case copy

    var title: String {
        switch self {
        case .paste: ResultAction.pasteTitle
        case .copy: ResultAction.copyTitle
        }
    }
}

/// The prompt of an AI command, with `{text}` where the input goes.
struct AIPromptTemplate: Equatable {
    static let textPlaceholder = "{text}"

    let template: String

    /// The prompt with `text`, trimmed, in place of the placeholder.
    func render(text: String) -> String {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return template.replacingOccurrences(of: Self.textPlaceholder, with: trimmedText)
    }
}

/// An AI command as data: a launcher keyword, a title, a prompt, and the
/// footer actions of its result panel. A new command adds an entry to
/// `builtInCommands` instead of new code.
struct AICommand: Equatable {
    /// The first query word that runs the command on the text after it,
    /// such as `proofread` in `proofread i has a pen`.
    let keyword: String
    /// The name of the launcher row and the title of the result panel.
    let title: String
    let symbolName: String
    let promptTemplate: AIPromptTemplate
    /// The footer actions for a selection. The first one is the default one,
    /// which Return runs once the answer is complete.
    let selectionActions: [AICommandResultAction]

    /// The footer actions for `input`. Typed text gets Copy alone, which
    /// runs on Return: a selection captured before the launcher opened is
    /// unrelated to the typed text, and Paste would overwrite it.
    func makeResultActions(for input: AICommandInput) -> [AICommandResultAction] {
        switch input {
        case .selection:
            return selectionActions
        case .typed:
            return [.copy]
        }
    }

    static let proofreadEnglish = AICommand(
        keyword: "proofread",
        title: "Proofread English",
        symbolName: "text.badge.checkmark",
        promptTemplate: AIPromptTemplate(
            template: """
                You are an editor of English text. Improve the text between the \
                <text> tags: fix grammar, spelling, and punctuation, and make \
                awkward wording natural and clear. Keep the meaning, the tone, and \
                the formatting, such as line breaks, lists, and Markdown.
                Answer with only the improved text: no explanation, no quotes, no \
                tags, and no preface.

                <text>
                {text}
                </text>
                """
        ),
        selectionActions: [.paste, .copy]
    )

    static let builtInCommands = [proofreadEnglish]
}

/// Fits the answer of a model into the place of the selection.
enum AICommandOutput {
    /// `answer`, trimmed, between the leading and trailing whitespace of
    /// `original`, so that pasting over a selection that ends with a line
    /// break keeps the line break.
    static func matchSurroundingWhitespace(of original: String, answer: String) -> String {
        let leadingWhitespace = original.prefix(while: \.isWhitespace)
        let trailingWhitespace = original.reversed().prefix(while: \.isWhitespace).reversed()
        let trimmedAnswer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(leadingWhitespace) + trimmedAnswer + String(trailingWhitespace)
    }
}
