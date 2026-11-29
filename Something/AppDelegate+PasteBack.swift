import AppKit

extension AppDelegate {
    /// Closes the launcher, then pastes `text` into `target`, replacing its
    /// selection. When the paste cannot happen, such as without the
    /// Accessibility permission, the text stays on the pasteboard and the app
    /// beeps.
    func pasteBack(_ text: String, into target: SourceApplication?) {
        // The launcher is key, so it leaves first to let the target take the
        // keyboard focus.
        window?.close()
        PasteBackPerformer.makeDefault().paste(
            text,
            into: target,
            completion: { outcome in
                guard case .leftOnPasteboard(let failure) = outcome else { return }
                NSLog("Something: pasted nothing (%@); the text is on the clipboard", "\(failure)")
                NSSound.beep()
            }
        )
    }
}
