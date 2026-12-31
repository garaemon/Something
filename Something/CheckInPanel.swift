import AppKit
import SwiftUI

/// Where the mascot stands when it asks without the launcher.
enum CheckInPanelLayout {
    static let bubbleWidth = 260.0
    static let size = CGSize(
        width: bubbleWidth + MascotPanelLayout.panelSize.width,
        height: MascotPanelLayout.panelSize.height
    )

    /// The bottom right corner of the screen, clear of the Dock.
    static func frame(within screenVisibleFrame: CGRect) -> CGRect {
        CGRect(
            x: screenVisibleFrame.maxX - size.width,
            y: screenVisibleFrame.minY,
            width: size.width,
            height: size.height
        )
    }
}

/// A transparent window with the mascot and its speech bubble. It never becomes
/// key, so that a question does not take the keys from the application in front.
/// Its buttons take clicks all the same.
final class CheckInPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    @MainActor
    static func make(content: CheckInView, frame: CGRect) -> CheckInPanel {
        let panel = CheckInPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // ARC owns the panel, as with the launcher window.
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        // A panel hides with its application by default, and the user answers
        // while another application is in front.
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces]
        // Hidden until the first frame of the mascot, as with MascotPanel.
        panel.alphaValue = 0
        let hostingView = FirstClickHostingView(rootView: content)
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        return panel
    }
}

/// Passes the first click to its buttons. AppKit otherwise drops a click on a
/// window that is not key.
private final class FirstClickHostingView: NSHostingView<CheckInView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
