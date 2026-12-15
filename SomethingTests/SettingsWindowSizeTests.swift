import SwiftUI
import XCTest

@testable import Something

// The settings form is taller than a 13-inch screen. A window sized to the
// full form reached below the screen, and a window around a bare scroll view
// shrank to its title bar.
@MainActor
final class SettingsWindowSizeTests: XCTestCase {
    private func makeWindowWithSettings() -> NSWindow {
        let suiteName = "SettingsWindowSizeTests.\(UUID().uuidString)"
        let userDefaults = UserDefaults(suiteName: suiteName)!
        addTeardownBlock { userDefaults.removePersistentDomain(forName: suiteName) }
        let settingsView = SettingsView(
            settings: AppSettings(userDefaults: userDefaults),
            sidedHotKeyMonitor: SidedHotKeyMonitor(
                installer: FakeKeyEventTapInstaller(),
                isAccessibilityTrusted: { false },
                runCommand: { _ in }
            ),
            fetchLLMModelNames: { _ in [] },
            quicklinkStore: QuicklinkStore(
                fileURL: URL(fileURLWithPath: "/nonexistent/quicklinks.json")
            )
        )
        let window = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: settingsView)
        addTeardownBlock { @MainActor in window.close() }
        waitForSettledHeight(of: window)
        return window
    }

    // SwiftUI measures the form after the first layout and resizes the window
    // on a later run loop turn, so a single layout pass reads a stale height.
    private func waitForSettledHeight(of window: NSWindow) {
        runMainLoop(until: { window.contentLayoutRect.height > 200 })
        var previousHeight = window.frame.height
        runMainLoop(until: {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            let currentHeight = window.frame.height
            defer { previousHeight = currentHeight }
            return currentHeight == previousHeight
        })
    }

    func test_should_show_the_settings_below_the_title_bar() {
        let window = makeWindowWithSettings()

        XCTAssertGreaterThan(window.contentLayoutRect.height, 200)
    }

    func test_should_keep_the_settings_window_within_the_screen() throws {
        let screen = try XCTUnwrap(NSScreen.main)
        let window = makeWindowWithSettings()

        XCTAssertLessThanOrEqual(window.frame.height, screen.visibleFrame.height)
    }
}
