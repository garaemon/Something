import AppKit
import XCTest

@testable import Something

final class PasteboardReaderTests: XCTestCase {
    private var pasteboard: NSPasteboard!

    override func setUp() {
        super.setUp()
        pasteboard = NSPasteboard.withUniqueName()
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
        super.tearDown()
    }

    private func write(_ text: String, markers: [NSPasteboard.PasteboardType] = []) {
        pasteboard.clearContents()
        pasteboard.declareTypes([.string] + markers, owner: nil)
        pasteboard.setString(text, forType: .string)
        markers.forEach { pasteboard.setData(Data(), forType: $0) }
    }

    func test_should_read_plain_text() {
        write("i has a pen")

        XCTAssertEqual(PasteboardReader.readShareableText(from: pasteboard), "i has a pen")
    }

    func test_should_not_read_text_that_a_password_manager_concealed() {
        write("hunter2", markers: [NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")])

        XCTAssertNil(PasteboardReader.readShareableText(from: pasteboard))
    }

    func test_should_not_read_transient_text() {
        write("123456", markers: [NSPasteboard.PasteboardType("org.nspasteboard.TransientType")])

        XCTAssertNil(PasteboardReader.readShareableText(from: pasteboard))
    }
}
