import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The settings window: the global hot keys, the git repositories folder, the
/// Dock icon, the folders whose files the launcher lists, the quicklinks, the
/// local language model, the keywords and prompts of the AI commands, and the
/// mascot's skin colors.
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var sidedHotKeyMonitor: SidedHotKeyMonitor
    /// Lists the models of the language model server for the model menu.
    let fetchLLMModelNames: LLMModelFetcher
    /// The file that the Quicklinks section reads and writes.
    let quicklinkStore: QuicklinkStore
    @State private var commandPickerGeneration = 0
    /// The height of the whole form, measured after layout. It starts at the
    /// screen limit so that the first frame of the window is not empty.
    @State private var formHeight = Self.maximumHeight

    private static let previewSize: CGFloat = 160

    /// The tallest the content may be: the visible part of the lowest screen
    /// without the title bar. The window keeps its place across opens, so it
    /// may sit on any screen, not only on the one that is main now.
    private static var maximumHeight: CGFloat {
        let visibleHeight = NSScreen.screens.map(\.visibleFrame.height).min() ?? 800
        return visibleHeight - titleBarAllowance
    }
    private static let titleBarAllowance: CGFloat = 40

    var body: some View {
        // The form is taller than a 13-inch screen, so a scroll view holds it.
        // A scroll view has no height of its own and the window would shrink
        // to its title bar, so the height is set from the measured form.
        ScrollView(.vertical) {
            form.onGeometryChange(for: CGFloat.self, of: \.size.height) { newHeight in
                formHeight = newHeight
            }
        }
        .frame(width: 560, height: min(formHeight, Self.maximumHeight))
    }

    private var form: some View {
        Form {
            Section("Launcher") {
                LabeledContent("Repositories folder") {
                    HStack {
                        Text((settings.repositoryRootPath as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(settings.repositoryRootPath)
                        Button("Choose…", action: chooseRepositoryRoot)
                    }
                }
                LabeledContent("Org directory") {
                    HStack {
                        Text((settings.orgDirectoryPath as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(settings.orgDirectoryPath)
                        Button("Choose…", action: chooseOrgDirectory)
                    }
                }
                Picker("Open on", selection: $settings.launcherScreenPlacement) {
                    ForEach(LauncherScreenPlacement.allCases) { placement in
                        Text(placement.title).tag(placement)
                    }
                }
                Toggle("Show icon in Dock", isOn: $settings.shouldShowDockIcon)
            }
            hotKeysSection
            fileFoldersSection
            QuicklinkSettingsSection(store: quicklinkStore)
            LanguageModelSettingsSection(settings: settings, fetchModelNames: fetchLLMModelNames)
            AICommandSettingsSection(settings: settings)
            TranslationSettingsSection(settings: settings)
            Section {
                HStack {
                    Spacer()
                    // Idle keeps the robot standing still at the center instead
                    // of replaying the entrance.
                    MascotView(
                        state: .idle,
                        query: "",
                        placement: .top,
                        model: settings.mascotModel
                    )
                    .frame(width: Self.previewSize, height: Self.previewSize)
                    Spacer()
                }
                Picker("Placement", selection: $settings.mascotPlacementPreference) {
                    ForEach(MascotPlacementPreference.allCases) { preference in
                        Text(preference.title).tag(preference)
                    }
                }
                ColorPicker(
                    "Head color",
                    selection: makeColorBinding(\.mascotHeadColor),
                    supportsOpacity: false
                )
                ColorPicker(
                    "Body color",
                    selection: makeColorBinding(\.mascotBodyColor),
                    supportsOpacity: false
                )
            } header: {
                Text("Mascot")
            } footer: {
                // The launcher's mascot exists only while the launcher is open,
                // and the launcher closes when this window takes focus.
                Text("The launcher's mascot takes the new colors and placement when it next opens.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Restore Defaults", action: settings.resetToDefaults)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var hotKeysSection: some View {
        Section {
            ForEach(settings.hotKeyBindings) { binding in
                HStack {
                    // The icon slot and the fixed picker width line up the recorders
                    // whether or not a row shows an icon.
                    HotKeyCommandIcon(command: binding.command)
                    Picker("Command", selection: makeCommandBinding(for: binding.id)) {
                        ForEach(HotKeyCommand.plainCommands, id: \.title) { command in
                            Text(command.title).tag(Optional(command))
                        }
                        if case .openApplication = binding.command {
                            Text(binding.command.title).tag(Optional(binding.command))
                        }
                        Divider()
                        ForEach(HotKeyCommand.aiCommands, id: \.title) { command in
                            Text(command.title).tag(Optional(command))
                        }
                        Divider()
                        Text("Open Application…").tag(HotKeyCommand?.none)
                    }
                    .labelsHidden()
                    .frame(width: 180, alignment: .leading)
                    .id(commandPickerGeneration)
                    HotKeyRecorderView(settings: settings, bindingID: binding.id)
                    Spacer(minLength: 0)
                    Button {
                        settings.removeHotKeyBinding(id: binding.id)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    // Without the last binding, an app with no Dock icon has no way in.
                    .disabled(settings.hotKeyBindings.count <= 1)
                    .help("Remove")
                }
            }
            Button("Add Hot Key", action: settings.addHotKeyBinding)
        } header: {
            Text("Hot Keys")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(
                    "Each hot key runs its command from any application. Bind a combination "
                        + "once. Turn on Left/Right, then record the shortcut, to bind one side "
                        + "of a modifier."
                )
                if let statusMessage = sidedHotKeyStatusMessage {
                    Text(statusMessage).foregroundStyle(.orange)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var sidedHotKeyStatusMessage: String? {
        switch sidedHotKeyMonitor.status {
        case .inactive, .active:
            return nil
        case .needsAccessibility:
            return "Left/Right hot keys are off until you allow Something in System Settings > "
                + "Privacy & Security > Accessibility."
        case .tapUnavailable:
            return "Left/Right hot keys are off because macOS refused the keyboard event tap."
        }
    }

    // A nil selection is the "Open Application…" entry. It opens a chooser
    // instead of changing the command, so that cancelling keeps the old one.
    private func makeCommandBinding(for bindingID: UUID) -> Binding<HotKeyCommand?> {
        Binding(
            get: {
                settings.hotKeyBindings.first { $0.id == bindingID }?.command ?? .openLauncher
            },
            set: { selectedCommand in
                if let selectedCommand {
                    settings.updateCommand(selectedCommand, forBindingID: bindingID)
                } else {
                    // Run the modal panel after this view update, not inside it.
                    DispatchQueue.main.async { chooseApplication(forBindingID: bindingID) }
                }
            }
        )
    }

    private func chooseApplication(forBindingID bindingID: UUID) {
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.applicationBundle]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.directoryURL = URL(fileURLWithPath: "/Applications")
        openPanel.prompt = "Choose"
        // The picker still shows "Open Application…" after a cancel, because
        // no setting changed; a new identity makes it show the saved command.
        defer { commandPickerGeneration += 1 }
        guard openPanel.runModal() == .OK, let applicationURL = openPanel.url else { return }
        let target = ApplicationTarget(
            path: applicationURL.path,
            bundleIdentifier: Bundle(url: applicationURL)?.bundleIdentifier
        )
        settings.updateCommand(.openApplication(target), forBindingID: bindingID)
    }

    private var fileFoldersSection: some View {
        Section {
            ForEach(settings.fileFolderPaths, id: \.self) { folderPath in
                HStack {
                    Text((folderPath as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(folderPath)
                    Spacer()
                    Button {
                        settings.removeFileFolder(folderPath)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove")
                }
            }
            Button("Add Folder…", action: addFileFolder)
        } header: {
            Text("File Folders")
        } footer: {
            Text("The launcher lists the files under these folders when you type a query.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// The panel and binding helpers live in an extension, which keeps the struct
// body under SwiftLint's type_body_length limit.
extension SettingsView {
    private func addFileFolder() {
        let openPanel = NSOpenPanel()
        openPanel.canChooseDirectories = true
        openPanel.canChooseFiles = false
        openPanel.allowsMultipleSelection = true
        guard openPanel.runModal() == .OK else { return }
        for folderURL in openPanel.urls {
            settings.addFileFolder(folderURL.path)
        }
    }

    private func chooseRepositoryRoot() {
        chooseDirectory(for: \.repositoryRootPath)
    }

    private func chooseOrgDirectory() {
        chooseDirectory(for: \.orgDirectoryPath)
    }

    private func chooseDirectory(for pathKeyPath: ReferenceWritableKeyPath<AppSettings, String>) {
        let openPanel = NSOpenPanel()
        openPanel.canChooseDirectories = true
        openPanel.canChooseFiles = false
        openPanel.allowsMultipleSelection = false
        openPanel.directoryURL = URL(
            fileURLWithPath: settings[keyPath: pathKeyPath],
            isDirectory: true
        )
        guard openPanel.runModal() == .OK, let chosenDirectory = openPanel.url else { return }
        settings[keyPath: pathKeyPath] = chosenDirectory.path
    }

    /// Bridges a "#RRGGBB" setting to the `Color` that `ColorPicker` edits.
    private func makeColorBinding(
        _ keyPath: ReferenceWritableKeyPath<AppSettings, String>
    ) -> Binding<Color> {
        Binding(
            get: {
                let components =
                    MascotModel.rgb(hex: settings[keyPath: keyPath]) ?? (red: 1, green: 1, blue: 1)
                return Color(
                    .sRGB,
                    red: components.red,
                    green: components.green,
                    blue: components.blue
                )
            },
            set: { newColor in
                // The scene builder reads sRGB hex, so a picker color from
                // another space, such as Display P3, is converted first.
                guard let hex = MascotSceneBuilder.hex(of: NSColor(newColor)) else { return }
                settings[keyPath: keyPath] = hex
            }
        )
    }
}

/// The 16 pt icon of the application that a hot key opens, or an empty slot of
/// the same size for any other command.
private struct HotKeyCommandIcon: View {
    let command: HotKeyCommand

    var body: some View {
        Group {
            if case .openApplication(let target) = command {
                Image(
                    nsImage: ApplicationIconCache.shared.loadIcon(
                        for: LaunchableApplication(name: target.name, url: target.url)
                    )
                )
                .resizable()
            } else {
                Color.clear
            }
        }
        .frame(width: 16, height: 16)
    }
}
