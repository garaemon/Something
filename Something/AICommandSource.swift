import Foundation

/// Lists the AI commands for the captured selection when the query matches a
/// command's title, such as `proof` for "Proofread English", and for the text
/// typed after a command keyword, such as `proofread i has a pen`. Picking
/// the row sends the request, so that typing never reaches the language
/// model.
struct AICommandSource: CandidateSource {
    /// The longest preview of the input that a row shows, in characters.
    static let maximumPreviewLength = 60

    let sourceID = CandidateSourceID("ai-command")
    let commands: [AICommand]
    /// The text that was selected before the launcher opened, if any.
    let selectedText: String?
    /// Runs a command on its input and shows the answer in the result panel.
    let runCommand: (AICommand, AICommandInput) -> Void

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        commands.compactMap { command in
            findInput(of: command, matching: query).map { makeCandidate(command, input: $0) }
        }
    }

    /// The selection when the query matches the command title, otherwise
    /// the text after the keyword when the query starts with the keyword.
    /// The title wins, so that `proofread eng` narrows to the command instead
    /// of proofreading "eng".
    private func findInput(of command: AICommand, matching query: String) -> AICommandInput? {
        if let selectedText, matchesTitle(of: command, selectedText: selectedText, query: query) {
            return .selection(selectedText)
        }
        return Self.extractTypedText(from: query, keyword: command.keyword).map { .typed($0) }
    }

    private func matchesTitle(of command: AICommand, selectedText: String, query: String) -> Bool {
        guard !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !query.trimmingCharacters(in: .whitespaces).isEmpty
        else { return false }
        return !ApplicationMatcher.filterItems([command.title], matching: query, name: { $0 })
            .isEmpty
    }

    // The input is part of the row identity: SwiftUI keeps a row whose
    // identifier stays, so the row would show the text typed a keystroke ago.
    private struct RowItem: Hashable {
        let commandID: AICommandID
        let input: AICommandInput
    }

    private func makeCandidate(_ command: AICommand, input: AICommandInput) -> LauncherCandidate {
        LauncherCandidate(
            id: LauncherCandidateID(
                sourceID: sourceID,
                item: RowItem(commandID: command.id, input: input)
            ),
            name: "\(command.title): \(Self.makePreview(of: input.text))",
            icon: .systemSymbol(command.symbolName),
            kind: .aiCommand,
            actions: [
                LauncherAction(title: command.title, perform: { runCommand(command, input) })
            ]
        )
    }

    /// The words after `keyword` when the first query word equals it in any
    /// case. Nil without the keyword or without text after it.
    static func extractTypedText(from query: String, keyword: String) -> String? {
        guard let typedText = KeywordQuery.extractText(from: query, keyword: keyword),
            !typedText.isEmpty
        else { return nil }
        return typedText
    }

    private static func makePreview(of text: String) -> String {
        let oneLineText = text.collapsingWhitespace()
        guard oneLineText.count > maximumPreviewLength else { return oneLineText }
        return oneLineText.prefix(maximumPreviewLength) + "…"
    }
}
