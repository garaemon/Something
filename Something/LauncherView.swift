import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Shows the windows of running applications, every application, and then the
/// git repositories under a query field, and narrows the list on each
/// keystroke, in the style of Emacs anything.el. A non-empty query also lists
/// the files of the file folders and web searches for it at the end. Tab or
/// C-z swaps the candidates for the actions of the highlighted row.
struct LauncherView: View {
    static let minimumSize = CGSize(width: 600, height: 400)

    // AppDelegate owns the view model and pushes rescans into it.
    @ObservedObject var viewModel: LauncherViewModel
    let dismiss: () -> Void
    let copyText: (String) -> Void
    @FocusState private var isQueryFieldFocused: Bool
    @State private var querySelection: TextSelection?

    var body: some View {
        VStack(spacing: 0) {
            TextField(
                viewModel.isShowingActions
                    ? "Actions for \(viewModel.actionTarget?.name ?? "")"
                    : "Window, Application, Repository, File, or Web Search",
                text: viewModel.isShowingActions ? $viewModel.actionQuery : $viewModel.query,
                selection: $querySelection
            )
            .textFieldStyle(.plain)
            .font(.title2)
            .padding(12)
            .focused($isQueryFieldFocused)
            .onSubmit(activateAndDismiss)
            .onKeyPress(phases: [.down, .repeat], action: handleKeyPress)
            Divider()
            if let resultPanel = viewModel.resultPanel {
                ResultPanelView(
                    panel: resultPanel,
                    copyText: copyText,
                    closePanel: viewModel.closeResult
                )
            } else if viewModel.isShowingActions {
                actionList
            } else {
                candidateList
            }
        }
        // A held key sends repeat presses, so a held Down keeps moving. The
        // handler sits on the container so that Esc still works after a click
        // in the selectable result text moves the focus off the query field.
        .onKeyPress(phases: [.down, .repeat], action: handleKeyPress)
        // NSHostingView shrinks the window to the view's minimum size, which
        // is tiny for a lazy list, so pin a usable minimum.
        .frame(minWidth: Self.minimumSize.width, minHeight: Self.minimumSize.height)
        // Focus on open was verified only with both mechanisms in place. The
        // onAppear assignment is deferred because SwiftUI ignores a focus change
        // before the window becomes key, and onAppear runs earlier than that.
        .defaultFocus($isQueryFieldFocused, true)
        // Put the caret at the end of the query. A focused NSTextField selects
        // its whole text, and the first key would replace a prefilled query,
        // such as the keyword that an AI command hot key types.
        .onAppear {
            DispatchQueue.main.async {
                isQueryFieldFocused = true
                querySelection = TextSelection(insertionPoint: viewModel.query.endIndex)
            }
        }
    }

    private var candidateList: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(viewModel.candidates) { candidate in
                        CandidateRow(
                            candidate: candidate,
                            isSelected: candidate == viewModel.selectedCandidate
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            viewModel.selectCandidate(candidate)
                            activateAndDismiss()
                        }
                    }
                }
            }
            .onChange(of: viewModel.selectedCandidate) { _, candidate in
                guard let candidate else { return }
                scrollProxy.scrollTo(candidate.id)
            }
        }
    }

    private var actionList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(viewModel.actions.enumerated()), id: \.offset) { index, action in
                    ActionRow(
                        title: action.title,
                        isSelected: index == viewModel.selectedActionIndex
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        viewModel.selectAction(at: index)
                        activateAndDismiss()
                    }
                }
            }
        }
    }

    private func handleKeyPress(_ keyPress: KeyPress) -> KeyPress.Result {
        let command = LauncherKeyBindings.resolve(
            key: keyPress.key,
            isControlPressed: keyPress.modifiers.contains(.control),
            isCommandPressed: keyPress.modifiers.contains(.command),
            isRepeat: keyPress.phase == .repeat
        )
        switch command {
        case .dismiss where viewModel.resultPanel != nil:
            viewModel.closeResult()
        case .moveSelection(let offset):
            viewModel.moveSelection(by: offset)
        case .dismiss:
            if !viewModel.hideActions() { dismiss() }
        case .showActions:
            viewModel.showActions()
        case .captureTask:
            if viewModel.activateTaskCapture() { dismiss() }
        case .swallow:
            break
        case nil:
            return .ignored
        }
        return .handled
    }

    // Keep the window open when no action runs, such as on an empty list or
    // a row without actions, so the user can keep typing.
    // An action that opens the result panel, such as an AI command, keeps the
    // launcher open so that the panel stays visible. Return in the panel runs
    // its default action, such as copying a translation, and then closes.
    private func activateAndDismiss() {
        if let resultPanel = viewModel.resultPanel {
            if resultPanel.performDefaultAction() { dismiss() }
            return
        }
        guard viewModel.activateSelection(), viewModel.resultPanel == nil else { return }
        dismiss()
    }
}

private struct ActionRow: View {
    let title: String
    let isSelected: Bool

    var body: some View {
        Text(title)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? Color.accentColor : Color.clear)
    }
}

private struct CandidateRow: View {
    // Every folder row shares the generic folder icon, because reading each
    // directory's own icon would hit the disk on every render.
    private static let folderIcon = NSWorkspace.shared.icon(for: .folder)

    let candidate: LauncherCandidate
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 8) {
            iconView
                .frame(width: 20, height: 20)
            // One line per row keeps the rows the same height when a long
            // window title meets the badge column.
            Text(candidate.name)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            KindBadge(kind: candidate.kind)
                .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .background(isSelected ? Color.accentColor : Color.clear)
    }

    @ViewBuilder private var iconView: some View {
        if case .emoji(let text) = candidate.icon {
            Text(text)
                .font(.system(size: 16))
        } else {
            Image(nsImage: icon)
                .resizable()
        }
    }

    private var icon: NSImage {
        switch candidate.icon {
        case .applicationBundle(let application):
            return ApplicationIconCache.shared.loadIcon(for: application)
        case .runningApplication(let processIdentifier):
            return ApplicationIconCache.shared.loadIcon(forProcess: processIdentifier)
        case .folder:
            return Self.folderIcon
        case .fileType(let fileExtension):
            return ApplicationIconCache.shared.loadIcon(forFileExtension: fileExtension)
        case .systemSymbol(let symbolName):
            return NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) ?? NSImage()
        case .emoji:
            // iconView draws an emoji as text instead.
            return NSImage()
        }
    }
}

// A fixed width lines the badges up in a column, so that the eye can scan
// the kinds down the right edge of the list.
private struct KindBadge: View {
    private static let width: CGFloat = 84

    let kind: LauncherCandidateKind

    var body: some View {
        Label(kind.label, systemImage: kind.symbolName)
            .labelStyle(.titleAndIcon)
            .font(.caption)
            .frame(width: Self.width, alignment: .leading)
    }
}

/// The result panel: the quoted source text, if any, above a scrolling answer,
/// with a footer of actions. The answer is selectable, except when it shows
/// the highlighted changes.
private struct ResultPanelView: View {
    @ObservedObject var panel: ResultPanelModel
    let copyText: (String) -> Void
    let closePanel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let sourceText = panel.sourceText {
                SourceTextView(text: sourceText)
                Divider()
            }
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            Divider()
            footer
        }
    }

    @ViewBuilder private var content: some View {
        switch panel.state {
        case .idle:
            EmptyView()
        case .loading:
            ProgressView().controlSize(.small)
        case .streaming(let text):
            Text(text).textSelection(.enabled)
        case .finished(let text):
            if let changes = panel.changes {
                // A selection would copy the struck-through words too, so the
                // highlighted text is not selectable; the Copy button copies
                // the answer alone.
                Text(Self.makeHighlightedText(changes))
            } else {
                Text(text).textSelection(.enabled)
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(Color.red)
                .textSelection(.enabled)
        }
    }

    /// The answer with its insertions underlined on a green background and the
    /// removed text of the input struck through in red, as in tracked
    /// changes. The underline and the strikethrough tell them apart without
    /// color.
    private static func makeHighlightedText(_ changes: [TextChange]) -> AttributedString {
        changes.reduce(into: AttributedString()) { highlightedText, change in
            switch change {
            case .unchanged(let text):
                highlightedText += AttributedString(text)
            case .inserted(let text):
                var insertedText = AttributedString(text)
                insertedText.backgroundColor = Color.green.opacity(0.3)
                insertedText.underlineStyle = .single
                highlightedText += insertedText
            case .removed(let text):
                var removedText = AttributedString(text)
                removedText.foregroundColor = Color.red
                removedText.strikethroughStyle = .single
                highlightedText += removedText
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(panel.title)
                .font(.caption)
                .foregroundStyle(Color.secondary)
            Spacer()
            ForEach(panel.actions) { action in
                Button(action.title) { panel.perform(action) }
                    .disabled(panel.state.text == nil)
            }
            if panel.showsBuiltInCopy {
                Button(ResultAction.copyTitle) { copyText(panel.state.text ?? "") }
                    .disabled(panel.state.text == nil)
            }
            Button("Back (Esc)", action: closePanel)
        }
        .padding(8)
    }
}

/// The text that a result panel works on, quoted above the answer. A long
/// selection is cut to a few lines, so that it leaves room for the answer;
/// the tooltip shows all of it.
private struct SourceTextView: View {
    private static let maximumLineCount = 4

    let text: String

    var body: some View {
        Text(text)
            .lineLimit(Self.maximumLineCount)
            .truncationMode(.tail)
            .foregroundStyle(Color.secondary)
            .help(text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 8)
            .overlay(alignment: .leading) {
                Rectangle().fill(Color.secondary.opacity(0.4)).frame(width: 2)
            }
            .padding(12)
    }
}
