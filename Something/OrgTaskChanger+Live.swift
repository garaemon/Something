import AppKit

/// Changes a task through the running Emacs. Tests must not run it, because it
/// edits the org files of the developer.
enum OrgTaskChanger {
    // Serial, so that two quick changes reach Emacs in order.
    private static let queue = DispatchQueue(
        label: "com.garaemon.Something.taskChange",
        qos: .userInitiated
    )

    /// Makes `change` in the background and calls `onSaved` on the main thread
    /// once the file holds it. Shows the heading in Emacs when its buffer still
    /// waits for a save, and an alert when the change failed.
    static func apply(
        _ change: OrgTaskChange,
        to task: OrgTask,
        onSaved: @escaping @MainActor () -> Void
    ) {
        let expression = change.makeExpression(
            for: task,
            now: Date(),
            calendar: Calendar(identifier: .gregorian)
        )
        queue.async {
            let result = EmacsClient.run(EmacsClient.makeEvaluateArguments(for: expression))
            let outcome = OrgTaskChangeOutcome(
                exitStatus: result?.exitStatus ?? 1,
                output: result?.output ?? ""
            )
            // A modal alert inside a block of the main queue would stop the
            // queue, and with it the launcher, until the user answers.
            RunLoop.main.perform {
                MainActor.assumeIsolated {
                    switch outcome {
                    case .saved: onSaved()
                    case .unsaved: OrgTaskOpener.openTask(at: task.location)
                    case .failed(let reason): showFailure(of: change, title: task.title, reason)
                    }
                }
            }
        }
    }

    @MainActor
    private static func showFailure(of change: OrgTaskChange, title: String, _ reason: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "\(change.actionTitle) failed for “\(title)”"
        alert.informativeText = "\(reason)."
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
