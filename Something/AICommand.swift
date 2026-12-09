import Foundation

/// The text that an AI command works on, and where the text came from.
enum AICommandInput: Hashable {
    /// The text selected in the application that was in front before the
    /// launcher opened, with its whitespace as selected.
    case selection(String)
    /// The text typed after the command keyword in the launcher.
    case typed(String)
    /// The text on the clipboard, for the keyword alone without a selection.
    case clipboard(String)

    var text: String {
        switch self {
        case .selection(let text), .typed(let text), .clipboard(let text):
            return text
        }
    }

    /// The selection or the clipboard, trimmed, for the result panel to show
    /// above the answer. Nil for typed text, which the query field already
    /// shows.
    var panelSourceText: String? {
        switch self {
        case .selection(let text), .clipboard(let text):
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .typed:
            return nil
        }
    }
}

/// A footer button of the result panel of an AI command.
enum AICommandResultAction: Equatable {
    /// Replaces the captured selection with the answer.
    case paste
    case copy
    /// Explains in a new panel why the answer changed the input. The model
    /// answers unless the answer equals the input.
    case explainChanges

    var title: String {
        switch self {
        case .paste: ResultAction.pasteTitle
        case .copy: ResultAction.copyTitle
        case .explainChanges: "Explain Changes"
        }
    }
}

/// The prompt of an AI command, with `{text}` where the input goes and
/// `{targetLanguage}` where the language to translate the input into goes.
struct AIPromptTemplate: Equatable {
    static let textPlaceholder = "{text}"
    static let targetLanguagePlaceholder = "{targetLanguage}"

    let template: String

    /// `text` as a template when it holds `{text}`. Nil otherwise, because the
    /// model would never see the input.
    static func parse(_ text: String) -> AIPromptTemplate? {
        guard text.contains(textPlaceholder) else { return nil }
        return AIPromptTemplate(template: text)
    }

    /// The prompt with `text`, trimmed, in place of `{text}`, and the name of
    /// the language of `languagePair` to translate the text into in place of
    /// `{targetLanguage}`.
    func render(
        text: String,
        languagePair: TranslationLanguagePair
    ) -> String {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetLanguage = languagePair.targetLanguage(forText: trimmedText)
        // The text goes in last, so that a placeholder typed in it stays as typed.
        return
            template
            .replacingOccurrences(of: Self.targetLanguagePlaceholder, with: targetLanguage.name)
            .replacingOccurrences(of: Self.textPlaceholder, with: trimmedText)
    }
}

/// The identity of a built-in AI command, which stays when the user renames
/// its keyword. The raw value keys the keyword and the prompt in the saved
/// settings.
enum AICommandID: String, CaseIterable, Codable {
    case proofreadEnglish
    case translate
}

/// An AI command as data: a launcher keyword, a title, a prompt, and the
/// footer actions of its result panel. A new command adds an entry to
/// `builtInCommands` instead of new code.
struct AICommand: Equatable {
    let id: AICommandID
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
    /// Whether the answer is a revision of the input, such as a proofread
    /// text, so that the result panel highlights what the answer changed.
    let revisesInput: Bool

    /// The footer actions for `input`, with Explain Changes last when the
    /// answer revises the input. Typed text and the clipboard get Copy
    /// instead of the selection actions, and Copy runs on Return: a selection
    /// captured before the launcher opened is unrelated to them, and Paste
    /// would overwrite it.
    func makeResultActions(for input: AICommandInput) -> [AICommandResultAction] {
        let inputActions: [AICommandResultAction] =
            switch input {
            case .selection: selectionActions
            case .typed, .clipboard: [.copy]
            }
        return revisesInput ? inputActions + [.explainChanges] : inputActions
    }

    /// The command with `newKeyword` as the first query word that runs it.
    func replacingKeyword(with newKeyword: String) -> AICommand {
        AICommand(
            id: id,
            keyword: newKeyword,
            title: title,
            symbolName: symbolName,
            promptTemplate: promptTemplate,
            selectionActions: selectionActions,
            revisesInput: revisesInput
        )
    }

    /// The command that sends `newTemplate` to the model.
    func replacingPromptTemplate(with newTemplate: AIPromptTemplate) -> AICommand {
        AICommand(
            id: id,
            keyword: keyword,
            title: title,
            symbolName: symbolName,
            promptTemplate: newTemplate,
            selectionActions: selectionActions,
            revisesInput: revisesInput
        )
    }

    /// `text` trimmed when it is one word, which the first query word can
    /// equal. Nil for an empty text or several words.
    static func parseKeyword(_ text: String) -> String? {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty, !trimmedText.contains(where: \.isWhitespace) else {
            return nil
        }
        return trimmedText
    }

    /// The commands whose keyword equals the keyword of another command in
    /// any case. The launcher lists every one of them for that keyword.
    static func findCommandsWithSharedKeywords(in commands: [AICommand]) -> Set<AICommandID> {
        let commandsByKeyword = Dictionary(grouping: commands) { $0.keyword.lowercased() }
        return Set(commandsByKeyword.values.filter { $0.count > 1 }.joined().map(\.id))
    }

    static let proofreadEnglish = AICommand(
        id: .proofreadEnglish,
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
        selectionActions: [.paste, .copy],
        revisesInput: true
    )

    static let translate = AICommand(
        id: .translate,
        keyword: "translate",
        title: "Translate",
        symbolName: "character.bubble",
        promptTemplate: AIPromptTemplate(
            template: """
                You are a professional translator. Translate the \
                text between the <text> tags into {targetLanguage}. Keep the \
                meaning, the tone, and the formatting, such as line breaks, lists, \
                and Markdown.
                Answer with only the translation: no explanation, no quotes, no \
                tags, and no preface.

                <text>
                {text}
                </text>
                """
        ),
        // Copy comes first, because a translation is mostly for reading.
        selectionActions: [.copy, .paste],
        revisesInput: false
    )

    static let builtInCommands = [proofreadEnglish, translate]

    /// The built-in command of `id`, before the keyword and the prompt of the
    /// settings apply.
    static func findBuiltInCommand(_ id: AICommandID) -> AICommand {
        switch id {
        case .proofreadEnglish: return proofreadEnglish
        case .translate: return translate
        }
    }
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
