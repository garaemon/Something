import AppKit
import ApplicationServices

extension PasteBackPerformer {
    /// Returns a performer wired to the system: the general pasteboard,
    /// `NSWorkspace`, the Accessibility API, a synthetic Cmd+V, and the main
    /// queue. Tests must not run it.
    static func makeDefault() -> PasteBackPerformer {
        PasteBackPerformer(
            pasteboard: GeneralSelectionPasteboard(),
            canPostPasteKey: { AXIsProcessTrusted() },
            activateApplication: activate,
            isApplicationFrontmost: isFrontmost,
            postPasteKey: { SyntheticKeyPoster.postCommandKey(SyntheticKeyPoster.pasteKeyCode) },
            schedule: { delay, work in
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    MainActor.assumeIsolated { work() }
                }
            },
            activationPollInterval: 0.02,
            maximumActivationPollCount: 25,
            pasteKeyDelay: 0.05,
            restoreDelay: 0.5
        )
    }

    private static func activate(_ application: SourceApplication) {
        let processIdentifier = application.processIdentifier
        guard let runningApplication = NSRunningApplication(processIdentifier: processIdentifier)
        else { return }
        // Under macOS 14 cooperative activation, this app must yield before
        // another app can take the front.
        NSApplication.shared.yieldActivation(to: runningApplication)
        runningApplication.activate(options: [])
        // activate(options:) can still leave this app in front, as noted in
        // WindowRaiser. The AX frontmost attribute switches reliably when the
        // Accessibility permission is granted, which Cmd+V needs anyway.
        let applicationElement = AXUIElementCreateApplication(processIdentifier)
        AXUIElementSetMessagingTimeout(applicationElement, AccessibilityMessaging.timeoutSeconds)
        AXUIElementSetAttributeValue(
            applicationElement,
            kAXFrontmostAttribute as CFString,
            kCFBooleanTrue
        )
    }

    private static func isFrontmost(_ application: SourceApplication) -> Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == application.processIdentifier
    }
}
