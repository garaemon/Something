import SwiftUI
import XCTest

@testable import Something

// The views hold little logic of their own, so these tests only check that
// each state of the section and of the editor sheet lays out.
@MainActor
final class QuicklinkSettingsSectionTests: XCTestCase {
    private func makeStore(contents: String) throws -> QuicklinkStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("quicklinks.json")
        try contents.write(to: fileURL, atomically: true, encoding: .utf8)
        return QuicklinkStore(fileURL: fileURL)
    }

    private func layOut<Content: View>(_ view: Content) -> NSHostingView<Content> {
        let hostingView = NSHostingView(rootView: view)
        hostingView.frame = NSRect(x: 0, y: 0, width: 560, height: 400)
        hostingView.layoutSubtreeIfNeeded()
        return hostingView
    }

    private let quicklinksJSON = """
        [{"name": "gh", "url": "https://github.com/search?q={query}"},
         {"name": "calc", "url": "file:///tmp", "application": "/System/Applications/Calculator.app"},
         {"name": "gone", "url": "x://", "application": "com.example.no-such-application"}]
        """

    func test_should_lay_out_the_quicklinks() throws {
        let section = QuicklinkSettingsSection(store: try makeStore(contents: quicklinksJSON))

        let hostingView = layOut(Form { section }.formStyle(.grouped))

        XCTAssertGreaterThan(hostingView.fittingSize.height, 0)
    }

    func test_should_lay_out_a_file_that_fails_to_parse() throws {
        let section = QuicklinkSettingsSection(store: try makeStore(contents: "[{"))

        let hostingView = layOut(Form { section }.formStyle(.grouped))

        XCTAssertGreaterThan(hostingView.fittingSize.height, 0)
    }

    func test_should_lay_out_the_sheet_of_a_quicklink_with_an_application() throws {
        let editor = QuicklinkEditor(store: try makeStore(contents: quicklinksJSON))

        let target = QuicklinkEditTarget.existing(
            index: 1,
            original: Quicklink(
                name: "calc",
                url: "file:///tmp",
                application: "/System/Applications/Calculator.app"
            )
        )

        let hostingView = layOut(QuicklinkEditorSheet(editor: editor, target: target))

        XCTAssertGreaterThan(hostingView.fittingSize.height, 0)
    }

    func test_should_lay_out_the_sheet_of_a_new_quicklink() throws {
        let editor = QuicklinkEditor(store: try makeStore(contents: quicklinksJSON))

        let hostingView = layOut(QuicklinkEditorSheet(editor: editor, target: .new))

        XCTAssertGreaterThan(hostingView.fittingSize.height, 0)
    }
}
