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

    /// The text after the keyword when the query starts with the keyword,
    /// otherwise the selection when the query matches the command title.
    private func findInput(of command: AICommand, matching query: String) -> AICommandInput? {
        if let typedText = Self.extractTypedText(from: query, keyword: command.keyword) {
            return .typed(typedText)
        }
        guard let selectedText,
            !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !query.trimmingCharacters(in: .whitespaces).isEmpty,
            !ApplicationMatcher.filterItems([command.title], matching: query, name: { $0 })
                .isEmpty
        else { return nil }
        return .selection(selectedText)
    }

    private func makeCandidate(_ command: AICommand, input: AICommandInput) -> LauncherCandidate {
        LauncherCandidate(
            id: LauncherCandidateID(sourceID: sourceID, item: command.keyword),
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
        let words = query.split(
            maxSplits: 1,
            omittingEmptySubsequences: true,
            whereSeparator: \.isWhitespace
        )
        guard words.count == 2, words[0].lowercased() == keyword else { return nil }
        let typedText = words[1].trimmingCharacters(in: .whitespaces)
        return typedText.isEmpty ? nil : typedText
    }

    // A row has one line, and a selection can span many.
    private static func makePreview(of text: String) -> String {
        let oneLineText = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard oneLineText.count > maximumPreviewLength else { return oneLineText }
        return oneLineText.prefix(maximumPreviewLength) + "…"
    }
}
