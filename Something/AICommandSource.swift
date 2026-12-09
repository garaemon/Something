import Foundation

/// How a query reaches an AI command.
enum AICommandMatch: String, CaseIterable {
    /// The first query word is the keyword: the text after it, or the
    /// selection for the keyword alone, or the clipboard for the keyword and a
    /// space without a selection.
    case shortcut
    /// The query matches the title, and the command works on the selection.
    case title
}

/// Lists the AI commands for the captured selection when the query matches a
/// command's title, such as `proof` for "Proofread English", and for the text
/// typed after a command keyword, such as `proofread i has a pen`. The keyword
/// alone works on the selection. Without a selection, the keyword followed by
/// a space works on the clipboard. Picking the row sends the request, so that
/// typing never reaches the language model. The launcher lists the shortcut
/// matches near the top and the title matches lower, because a one-letter
/// title match is in most names.
struct AICommandSource: CandidateSource {
    /// The longest preview of the input that a row shows, in characters.
    static let maximumPreviewLength = 60

    let commands: [AICommand]
    /// The kind of match that this source lists.
    let match: AICommandMatch
    /// The text that was selected before the launcher opened, if any.
    let selectedText: String?
    /// The text on the clipboard, if any. Read only by the shortcut source
    /// for the keyword alone without a selection, because macOS may alert the
    /// user about every read.
    let readClipboardText: () -> String?
    /// Runs a command on its input and shows the answer in the result panel.
    let runCommand: (AICommand, AICommandInput) -> Void

    // Each kind of match gets its own identifier, because the launcher tells
    // sources apart by it.
    var sourceID: CandidateSourceID {
        CandidateSourceID("ai-command-\(match.rawValue)")
    }

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        commands.compactMap { command in
            guard let foundInput = findInput(of: command, matching: query),
                foundInput.match == match
            else { return nil }
            return makeCandidate(command, input: foundInput.input)
        }
    }

    private struct FoundInput {
        let input: AICommandInput
        let match: AICommandMatch
    }

    /// The selection for the keyword alone, then the selection when the query
    /// matches the command title, otherwise the text after the keyword, or
    /// the clipboard for the keyword and a space without a selection. The title
    /// wins over the text, so that `proofread eng` narrows to the command
    /// instead of proofreading "eng".
    private func findInput(of command: AICommand, matching query: String) -> FoundInput? {
        let isKeywordAlone = KeywordQuery.extractText(from: query, keyword: command.keyword) == ""
        if let selectedText, hasText(selectedText) {
            if isKeywordAlone {
                return FoundInput(input: .selection(selectedText), match: .shortcut)
            }
            if matchesTitle(of: command, query: query) {
                return FoundInput(input: .selection(selectedText), match: .title)
            }
        }
        // Only a space after the keyword reads the clipboard, so that typing a
        // name that starts with a short keyword, such as `tr` in `trello`,
        // reads nothing. The title source never lists the clipboard.
        if isKeywordAlone, match == .shortcut, query.last?.isWhitespace == true {
            guard let clipboardText = readClipboardText(), hasText(clipboardText) else {
                return nil
            }
            return FoundInput(input: .clipboard(clipboardText), match: .shortcut)
        }
        return Self.extractTypedText(from: query, keyword: command.keyword).map {
            FoundInput(input: .typed($0), match: .shortcut)
        }
    }

    // Stops at the first letter, because the clipboard may hold a long text.
    private func hasText(_ text: String) -> Bool {
        text.contains { !$0.isWhitespace }
    }

    private func matchesTitle(of command: AICommand, query: String) -> Bool {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        return !ApplicationMatcher.filterItems([command.title], matching: query, name: { $0 })
            .isEmpty
    }

    // The typed text is part of the row identity: SwiftUI keeps a row whose
    // identifier stays, so the row would show the text typed a keystroke ago.
    // The selection and the clipboard stay while the launcher is open, and
    // SwiftUI hashes the identifier on every render, so their text stays out.
    private enum RowInputKey: Hashable {
        case selection
        case typed(String)
        case clipboard

        init(_ input: AICommandInput) {
            switch input {
            case .selection: self = .selection
            case .typed(let text): self = .typed(text)
            case .clipboard: self = .clipboard
            }
        }
    }

    private struct RowItem: Hashable {
        let commandID: AICommandID
        let inputKey: RowInputKey
    }

    private func makeCandidate(_ command: AICommand, input: AICommandInput) -> LauncherCandidate {
        LauncherCandidate(
            id: LauncherCandidateID(
                sourceID: sourceID,
                item: RowItem(commandID: command.id, inputKey: RowInputKey(input))
            ),
            name:
                "\(Self.makeLabel(of: command, input: input)): \(Self.makePreview(of: input.text))",
            icon: .systemSymbol(command.symbolName),
            kind: .aiCommand,
            actions: [
                LauncherAction(title: command.title, perform: { runCommand(command, input) })
            ]
        )
    }

    /// A reader that calls `read` on its first call only and returns that
    /// result ever after. The launcher lists its candidates again for every
    /// rescanned source, and each read may alert the user.
    static func cacheFirstRead(of read: @escaping () -> String?) -> () -> String? {
        let cache = FirstReadCache(read: read)
        return { cache.readOnce() }
    }

    /// True when the shortcut of `command` is the dictionary prefix. The
    /// shortcut rows come before the dictionary row, so Return runs the
    /// command instead of the lookup.
    static func overridesDictionaryLookup(_ command: AICommand) -> Bool {
        command.keyword.lowercased() == DictionarySource.prefix.lowercased()
    }

    /// The words after `keyword` when the first query word equals it in any
    /// case. Nil without the keyword or without text after it.
    static func extractTypedText(from query: String, keyword: String) -> String? {
        guard let typedText = KeywordQuery.extractText(from: query, keyword: keyword),
            !typedText.isEmpty
        else { return nil }
        return typedText
    }

    private static func makeLabel(of command: AICommand, input: AICommandInput) -> String {
        switch input {
        case .selection, .typed:
            return command.title
        case .clipboard:
            return "\(command.title) (Clipboard)"
        }
    }

    // Collapses whitespace only up to the cut, because the clipboard may hold
    // a long text and the launcher lists the rows on every keystroke.
    private static func makePreview(of text: String) -> String {
        var preview = ""
        var previewLength = 0
        var followsWhitespace = false
        for character in text {
            guard !character.isWhitespace else {
                followsWhitespace = previewLength > 0
                continue
            }
            let nextPart = followsWhitespace ? " \(character)" : String(character)
            followsWhitespace = false
            guard previewLength + nextPart.count <= maximumPreviewLength else {
                let remainingLength = maximumPreviewLength - previewLength
                return preview + nextPart.prefix(remainingLength) + "…"
            }
            preview += nextPart
            previewLength += nextPart.count
        }
        return preview
    }
}

/// The result of the first call of a reader, kept for later calls.
private final class FirstReadCache {
    private let read: () -> String?
    private var cachedResult: String??

    init(read: @escaping () -> String?) {
        self.read = read
    }

    func readOnce() -> String? {
        if let cachedResult {
            return cachedResult
        }
        let result = read()
        cachedResult = .some(result)
        return result
    }
}
