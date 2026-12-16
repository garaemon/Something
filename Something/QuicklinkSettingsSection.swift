import AppKit
import SwiftUI

/// The quicklinks part of the settings window: the quicklinks of
/// `quicklinks.json` with add, edit, and remove buttons. A file that does not
/// parse shows its error instead, and the section writes nothing.
struct QuicklinkSettingsSection: View {
    @StateObject private var editor: QuicklinkEditor
    @State private var editTarget: QuicklinkEditTarget?

    init(store: QuicklinkStore) {
        _editor = StateObject(wrappedValue: QuicklinkEditor(store: store))
    }

    var body: some View {
        Section {
            switch editor.state {
            case .editable(let quicklinks):
                ForEach(Array(quicklinks.enumerated()), id: \.offset) { index, quicklink in
                    makeRow(quicklink, at: index)
                }
            case .readOnly(let reason):
                Text("Cannot read quicklinks.json: \(reason)")
                    .foregroundStyle(.orange)
            }
            // The sheet hangs on one row, because a grouped Form hands the
            // modifiers of a Section to each of its rows. The row stays in
            // both states, so that a save that finds a broken file keeps the
            // sheet open with its error.
            HStack {
                if case .editable = editor.state {
                    Button("Add Quicklink…") { editTarget = .new }
                }
                // The window does not watch the file, so a hand edit shows on
                // the next open or on Reload.
                Button("Reload", action: editor.reload)
            }
            .sheet(item: $editTarget) { target in
                QuicklinkEditorSheet(editor: editor, target: target)
            }
        } header: {
            Text("Quicklinks")
        } footer: {
            makeFooter()
        }
    }

    private func makeRow(_ quicklink: Quicklink, at index: Int) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(quicklink.name)
                Text(quicklink.url)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(quicklink.url)
            }
            Spacer()
            if let application = quicklink.application {
                QuicklinkApplicationLabel(application: application)
            }
            Button {
                editTarget = .existing(index: index, original: quicklink)
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .help("Edit")
            Button {
                _ = editor.remove(at: index)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Remove")
        }
    }

    private func makeFooter() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(
                "Type the name of a quicklink in the launcher to open its URL. In the URL, "
                    + "{query} stands for the words after the name. The quicklinks live in "
                    + (editor.store.fileURL.path as NSString).abbreviatingWithTildeInPath
                    + ", which you can also edit by hand."
            )
            if let removeErrorMessage = editor.removeErrorMessage {
                Text(removeErrorMessage).foregroundStyle(.orange)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// The sheet that adds a quicklink or edits one. It stays open and says why
/// when the quicklink cannot be saved.
struct QuicklinkEditorSheet: View {
    @ObservedObject var editor: QuicklinkEditor
    let target: QuicklinkEditTarget
    @State private var draft: QuicklinkDraft
    @State private var errorMessage: String?
    @Environment(\.dismiss)
    private var dismiss

    init(editor: QuicklinkEditor, target: QuicklinkEditTarget) {
        self.editor = editor
        self.target = target
        _draft = State(initialValue: Self.makeInitialDraft(for: target))
    }

    var body: some View {
        Form {
            TextField("Name", text: $draft.name, prompt: Text("gh"))
            TextField(
                "URL",
                text: $draft.url,
                prompt: Text("https://github.com/search?q={query}")
            )
            LabeledContent("Application") {
                HStack {
                    if let application = draft.application {
                        QuicklinkApplicationLabel(application: application)
                        Button("Use Default") { draft.application = nil }
                    } else {
                        Text("Default").foregroundStyle(.secondary)
                    }
                    Button("Choose…", action: chooseApplication)
                }
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
            }
        }
    }

    private func save() {
        errorMessage = editor.save(draft, for: target).errorMessage
        if errorMessage == nil { dismiss() }
    }

    private func chooseApplication() {
        guard let applicationURL = ApplicationChooser.chooseApplicationURL() else { return }
        // A bundle identifier still finds the application after it moves.
        draft.application = Bundle(url: applicationURL)?.bundleIdentifier ?? applicationURL.path
    }

    private static func makeInitialDraft(for target: QuicklinkEditTarget) -> QuicklinkDraft {
        switch target {
        case .new:
            return QuicklinkDraft()
        case .existing(_, let original):
            return QuicklinkDraft(original)
        }
    }
}

/// The icon and the name of the application that a quicklink names by bundle
/// identifier or path, or the reference itself when no such application exists.
struct QuicklinkApplicationLabel: View {
    let application: String

    var body: some View {
        if let applicationURL = QuicklinkOpener.findApplication(application) {
            let name = FileManager.default.displayName(atPath: applicationURL.path)
            HStack(spacing: 4) {
                Image(
                    nsImage: ApplicationIconCache.shared.loadIcon(
                        for: LaunchableApplication(name: name, url: applicationURL)
                    )
                )
                .resizable()
                .frame(width: 16, height: 16)
                Text(name)
            }
            .help(application)
        } else {
            Text(application)
                .foregroundStyle(.orange)
                .help("No application has this bundle identifier or path.")
        }
    }
}
