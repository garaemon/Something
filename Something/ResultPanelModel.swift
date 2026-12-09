import Foundation

/// Where a result panel stands, from the request start to its outcome.
enum ResultPanelState: Equatable {
    case idle
    /// The request started, and no text has arrived yet.
    case loading
    case streaming(String)
    case finished(String)
    case failed(String)

    /// The text received so far, or nil before the first chunk and after a
    /// failure.
    var text: String? {
        switch self {
        case .streaming(let text), .finished(let text):
            return text
        case .idle, .loading, .failed:
            return nil
        }
    }
}

/// A button in the footer of a result panel.
struct ResultAction: Identifiable {
    static let copyTitle = "Copy"
    static let pasteTitle = "Paste"

    let id = UUID()
    let title: String
    /// Whether the action takes the place of the panel's own Copy button,
    /// so that the footer never shows two Copy buttons.
    var replacesBuiltInCopy = false
    /// Whether the action waits for the whole answer, such as an action that
    /// replaces the panel and would drop the rest of the stream.
    var requiresFinishedText = false
    /// Receives the text that the panel shows.
    let perform: (String) -> Void
}

/// State of one result panel: a title, the text of an async stream as it
/// arrives, and the footer actions. AI commands, such as the dictionary,
/// stream into it.
@MainActor
final class ResultPanelModel: ObservableObject {
    @Published private(set) var state = ResultPanelState.idle
    /// What the finished answer changed in `changeBaseText`, for the view to
    /// highlight. Nil before the answer finishes, without a base text, for an
    /// answer equal to the base text, and for texts too long to compare.
    @Published private(set) var changes: [TextChange]?

    let title: String
    /// The text that the request works on, shown above the answer so that
    /// the user can compare them. Nil when the caller shows the text
    /// elsewhere, such as in the query field or the panel title.
    let sourceText: String?
    /// The text that the answer revises, such as a selection to proofread.
    /// Nil when the answer is not a revision, such as a translation.
    let changeBaseText: String?
    let actions: [ResultAction]
    private var streamTask: Task<Void, Never>?
    private var changesTask: Task<Void, Never>?

    /// Whether the footer shows its own Copy button, which copies the text
    /// as it is. False when an action already copies.
    var showsBuiltInCopy: Bool {
        !actions.contains { $0.replacesBuiltInCopy }
    }

    init(
        title: String,
        sourceText: String? = nil,
        changeBaseText: String? = nil,
        actions: [ResultAction]
    ) {
        self.title = title
        self.sourceText = sourceText
        self.changeBaseText = changeBaseText
        self.actions = actions
    }

    deinit {
        streamTask?.cancel()
        changesTask?.cancel()
    }

    /// Shows `loading` at once, then the accumulated text of `stream` as
    /// chunks arrive. A thrown error ends in `failed` with its description.
    /// Replaces a stream that is still running.
    func start(stream: AsyncThrowingStream<String, Error>) {
        streamTask?.cancel()
        changesTask?.cancel()
        state = .loading
        changes = nil
        streamTask = Task { [weak self] in
            await Self.consume(stream, show: { [weak self] in self?.show($0) })
        }
    }

    /// Stops the stream and returns to `idle` without changes. Late chunks
    /// and the result of a running comparison are dropped.
    func cancel() {
        streamTask?.cancel()
        changesTask?.cancel()
        state = .idle
        changes = nil
    }

    /// Runs `action` with the current text. Does nothing when `canPerform`
    /// says no.
    func perform(_ action: ResultAction) {
        guard canPerform(action), let text = state.text else { return }
        action.perform(text)
    }

    /// Whether `action` can run now: after the first chunk, and after the
    /// last one for an action that requires the finished text.
    func canPerform(_ action: ResultAction) -> Bool {
        switch state {
        case .finished: true
        case .streaming: !action.requiresFinishedText
        case .idle, .loading, .failed: false
        }
    }

    /// Runs the first action, the default one, with the finished text, as
    /// Return does. Does nothing while the text still streams, so that an
    /// action never reads half an answer.
    ///
    /// - Returns: Whether an action ran.
    @discardableResult
    func performDefaultAction() -> Bool {
        guard case .finished(let text) = state, let action = actions.first else { return false }
        action.perform(text)
        return true
    }

    /// Returns after the stream task and the comparison of the finished
    /// text end, including after a cancel. For tests.
    func waitUntilDone() async {
        await streamTask?.value
        await changesTask?.value
    }

    // The task reaches the panel only through the weak `show` closure, so that
    // a panel with a stream that never ends still deallocates, and its deinit
    // cancels the task.
    private static func consume(
        _ stream: AsyncThrowingStream<String, Error>,
        show: @MainActor (ResultPanelState) -> Void
    ) async {
        var accumulatedText = ""
        do {
            for try await chunk in stream {
                guard !Task.isCancelled else { return }
                accumulatedText += chunk
                show(.streaming(accumulatedText))
            }
            guard !Task.isCancelled else { return }
            show(.finished(accumulatedText))
        } catch {
            guard !Task.isCancelled else { return }
            show(.failed(error.localizedDescription))
        }
    }

    private func show(_ newState: ResultPanelState) {
        state = newState
        guard case .finished(let answer) = newState, let changeBaseText else { return }
        let original = changeBaseText.trimmingCharacters(in: .whitespacesAndNewlines)
        let revised = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        // The comparison of two long texts fills a table of millions of cells,
        // so it runs off the main thread, and the plain text shows meanwhile.
        changesTask = Task { [weak self] in
            let changes = await Task.detached(priority: .userInitiated) {
                WordDiff.makeChanges(from: original, to: revised)
            }.value
            guard !Task.isCancelled, let changes, Self.containsEdits(changes) else { return }
            self?.changes = changes
        }
    }

    // An answer equal to the input has nothing to highlight, and the plain
    // text stays selectable.
    private static func containsEdits(_ changes: [TextChange]) -> Bool {
        changes.contains { change in
            switch change {
            case .unchanged: false
            case .inserted, .removed: true
            }
        }
    }
}
