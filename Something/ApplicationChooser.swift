import AppKit

/// Asks the user for an application bundle, for the settings that open one.
enum ApplicationChooser {
    /// Runs a modal open panel for one `.app` bundle, starting in
    /// /Applications, and returns its URL, or nil when the user cancels.
    @MainActor
    static func chooseApplicationURL() -> URL? {
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.applicationBundle]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.directoryURL = URL(fileURLWithPath: "/Applications")
        openPanel.prompt = "Choose"
        guard openPanel.runModal() == .OK else { return nil }
        return openPanel.url
    }
}
