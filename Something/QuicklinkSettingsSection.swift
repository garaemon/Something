import AppKit
import SwiftUI

/// The quicklinks part of the settings window: the quicklinks of
/// `quicklinks.json` with add, edit, and remove buttons. A file that does not
/// parse shows its error instead, and the section writes nothing.
struct QuicklinkSettingsSection: View {
    @StateObject private var editor: QuicklinkEditor
    @State private var editTarget: QuicklinkEditTarget?
    @State private var removeErrorMessage: String?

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
                Button("Add Quicklink…") { editTarget = .new }
            case .readOnly(let reason):
                Text("Cannot read quicklinks.json: \(reason)")
                    .foregroundStyle(.orange)
                Button("Reload", action: editor.reload)
            }
        } header: {
            Text("Quicklinks")
        } footer: {
            makeFooter()
        }
        .sheet(item: $editTarget) { target in
            QuicklinkEditorSheet(editor: editor, target: target)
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
                editTarget = .existing(index: index)
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .help("Edit")
            Button {
                removeQuicklink(at: index)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Remove")
        }
    }

    private func removeQuicklink(at index: Int) {
        removeErrorMessage = editor.remove(at: index).errorMessage
    }

    private func makeFooter() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(
                "Type the name of a quicklink in the launcher to open its URL. In the URL, "
                    + "{query} stands for the words after the name. The quicklinks live in "
                    + (editor.store.fileURL.path as NSString).abbreviatingWithTildeInPath
                    + ", which you can also edit by hand."
            )
            if let removeErrorMessage {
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
        _draft = State(initialValue: Self.makeInitialDraft(editor: editor, target: target))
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
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.applicationBundle]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.directoryURL = URL(fileURLWithPath: "/Applications")
        openPanel.prompt = "Choose"
        guard openPanel.runModal() == .OK, let applicationURL = openPanel.url else { return }
        // A bundle identifier still finds the application after it moves.
        draft.application = Bundle(url: applicationURL)?.bundleIdentifier ?? applicationURL.path
    }

    private static func makeInitialDraft(
        editor: QuicklinkEditor,
        target: QuicklinkEditTarget
    ) -> QuicklinkDraft {
        guard case .existing(let index) = target, case .editable(let quicklinks) = editor.state,
            quicklinks.indices.contains(index)
        else {
            return QuicklinkDraft()
        }
        return QuicklinkDraft(quicklinks[index])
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
