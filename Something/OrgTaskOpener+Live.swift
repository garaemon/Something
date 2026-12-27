import AppKit

/// Opens the heading of a task in Emacs. Tests must not run it, because it
/// starts processes and brings other applications to the front.
enum OrgTaskOpener {
    private static let emacsBundleIdentifier = "org.gnu.Emacs"

    /// Shows the heading in the running Emacs. Without an Emacs server, opens
    /// the file at its start instead, in Emacs if it is installed.
    static func openTask(at location: OrgTaskLocation) {
        // The process can block while Emacs is busy.
        DispatchQueue.global(qos: .userInitiated).async {
            let didShowHeading = showHeading(at: location)
            DispatchQueue.main.async {
                if didShowHeading { raiseEmacs() } else { openFile(location.fileURL) }
            }
        }
    }

    private static func showHeading(at location: OrgTaskLocation) -> Bool {
        guard let executable = EmacsClient.findExecutable() else { return false }
        let process = Process()
        process.executableURL = executable
        process.arguments = EmacsClient.makeOpenArguments(for: location)
        process.environment = EmacsClient.makeEnvironment(from: ProcessInfo.processInfo.environment)
        do {
            try process.run()
        } catch {
            NSLog("Failed to run %@: %@", executable.path, error.localizedDescription)
            return false
        }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    // Opening a running application brings it to the front. An Emacs in a
    // terminal has no bundle and stays where it is.
    private static func raiseEmacs() {
        let runningEmacs = NSRunningApplication.runningApplications(
            withBundleIdentifier: emacsBundleIdentifier
        )
        guard let bundleURL = runningEmacs.first?.bundleURL else { return }
        NSWorkspace.shared.openApplication(
            at: bundleURL,
            configuration: NSWorkspace.OpenConfiguration()
        )
    }

    private static func openFile(_ fileURL: URL) {
        let emacsURL = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: emacsBundleIdentifier
        )
        guard let emacsURL else {
            if !NSWorkspace.shared.open(fileURL) { NSSound.beep() }
            return
        }
        NSWorkspace.shared.open(
            [fileURL],
            withApplicationAt: emacsURL,
            configuration: NSWorkspace.OpenConfiguration()
        )
    }
}
