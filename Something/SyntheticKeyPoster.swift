import ApplicationServices
import Carbon.HIToolbox

/// Posts synthetic Command shortcuts, such as Cmd+C and Cmd+V, to the
/// frontmost application.
enum SyntheticKeyPoster {
    static let copyKeyCode = CGKeyCode(kVK_ANSI_C)
    static let pasteKeyCode = CGKeyCode(kVK_ANSI_V)

    /// Posts Cmd plus `keyCode` and returns whether the events were sent.
    ///
    /// Posting a key event needs the Accessibility permission. Without it the
    /// event is dropped silently, so this returns false and the caller must
    /// not wait for the shortcut to take effect.
    static func postCommandKey(_ keyCode: CGKeyCode) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        // A hot key fires on key down, so the user may still hold its
        // modifiers. A private state keeps them out of the event: Cmd+Shift+C
        // would not copy.
        let source = CGEventSource(stateID: .privateState)
        guard
            let keyDown = CGEvent(
                keyboardEventSource: source,
                virtualKey: keyCode,
                keyDown: true
            ),
            let keyUp = CGEvent(
                keyboardEventSource: source,
                virtualKey: keyCode,
                keyDown: false
            )
        else {
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}
