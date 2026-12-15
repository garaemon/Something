import XCTest

@testable import Something

final class QuicklinkDraftTests: XCTestCase {
    private func validate(
        name: String = "gh",
        url: String = "https://github.com/search?q={query}",
        application: String? = nil,
        otherNames: [String] = []
    ) -> Result<Quicklink, QuicklinkValidationError> {
        QuicklinkDraft(name: name, url: url, application: application)
            .validate(otherNames: otherNames)
    }

    func test_should_accept_a_valid_draft() {
        XCTAssertEqual(
            validate(application: "com.apple.Safari"),
            .success(
                Quicklink(
                    name: "gh",
                    url: "https://github.com/search?q={query}",
                    application: "com.apple.Safari"
                )
            )
        )
    }

    func test_should_trim_the_name_and_the_url() {
        XCTAssertEqual(
            validate(name: " gh ", url: " https://github.com\n"),
            .success(Quicklink(name: "gh", url: "https://github.com"))
        )
    }

    func test_should_reject_an_empty_name() {
        XCTAssertEqual(validate(name: "  "), .failure(.emptyName))
    }

    func test_should_reject_a_name_with_whitespace() {
        XCTAssertEqual(validate(name: "git hub"), .failure(.nameWithWhitespace))
    }

    func test_should_reject_a_duplicate_name_in_any_case() {
        XCTAssertEqual(validate(name: "GH", otherNames: ["gh"]), .failure(.duplicateName))
    }

    func test_should_reject_a_url_that_does_not_parse() {
        XCTAssertEqual(validate(url: "http://exa mple.com/{query}"), .failure(.invalidURL))
    }

    func test_should_reject_a_url_without_a_scheme() {
        XCTAssertEqual(validate(url: "github.com"), .failure(.invalidURL))
    }

    func test_should_explain_every_validation_error() {
        let errors: [QuicklinkValidationError] = [
            .emptyName, .nameWithWhitespace, .duplicateName, .invalidURL,
        ]

        XCTAssertEqual(Set(errors.map(\.message)).count, errors.count)
    }

    func test_should_start_from_an_existing_quicklink() {
        let quicklink = Quicklink(name: "dl", url: "file:///tmp", application: "/A.app")

        XCTAssertEqual(QuicklinkDraft(quicklink).validate(otherNames: []), .success(quicklink))
    }
}

final class QuicklinkStoreSaveTests: XCTestCase {
    private func makeFileURL() -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("quicklinks.json")
    }

    func test_should_load_what_it_saved_in_a_new_folder() throws {
        let store = QuicklinkStore(fileURL: makeFileURL())
        let quicklinks = [
            Quicklink(name: "gh", url: "https://github.com/search?q={query}"),
            Quicklink(name: "dl", url: "file:///tmp", application: "com.apple.finder"),
        ]

        try store.save(quicklinks)

        XCTAssertEqual(store.load(), .loaded(quicklinks))
    }

    // An atomic write renames a new file over the path, which replaced a
    // symbolic link, such as one into a dotfiles repository, with a file.
    func test_should_write_through_a_symbolic_link() throws {
        let linkURL = makeFileURL()
        let targetURL = linkURL.deletingLastPathComponent().appendingPathComponent("target.json")
        let store = QuicklinkStore(fileURL: linkURL)
        try store.save([])
        try FileManager.default.moveItem(at: linkURL, to: targetURL)
        try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: targetURL)
        let quicklinks = [Quicklink(name: "gh", url: "https://github.com")]

        try store.save(quicklinks)

        XCTAssertEqual(QuicklinkStore(fileURL: targetURL).load(), .loaded(quicklinks))
    }

    func test_should_leave_out_a_missing_application() throws {
        let store = QuicklinkStore(fileURL: makeFileURL())

        try store.save([Quicklink(name: "gh", url: "https://github.com")])

        let text = try String(contentsOf: store.fileURL, encoding: .utf8)
        XCTAssertFalse(text.contains("application"), text)
    }
}

@MainActor
final class QuicklinkEditorTests: XCTestCase {
    private let github = Quicklink(name: "gh", url: "https://github.com/search?q={query}")
    private let downloads = Quicklink(name: "dl", url: "file:///tmp")

    private func makeStore(contents: String?) throws -> QuicklinkStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("quicklinks.json")
        if let contents { try contents.write(to: fileURL, atomically: true, encoding: .utf8) }
        return QuicklinkStore(fileURL: fileURL)
    }

    private func makeEditor(with quicklinks: [Quicklink]) throws -> QuicklinkEditor {
        let store = try makeStore(contents: nil)
        try store.save(quicklinks)
        return QuicklinkEditor(store: store)
    }

    func test_should_list_the_quicklinks_of_the_file() throws {
        let editor = try makeEditor(with: [github])

        XCTAssertEqual(editor.state, .editable([github]))
    }

    func test_should_be_read_only_when_the_file_fails_to_parse() throws {
        let editor = QuicklinkEditor(store: try makeStore(contents: "[{"))

        guard case .readOnly = editor.state else { return XCTFail("expected read-only") }
    }

    func test_should_append_a_new_quicklink_to_the_file() throws {
        let editor = try makeEditor(with: [github])

        _ = editor.save(QuicklinkDraft(downloads), for: .new)

        XCTAssertEqual(editor.store.load(), .loaded([github, downloads]))
    }

    func test_should_replace_an_existing_quicklink_in_place() throws {
        let editor = try makeEditor(with: [github, downloads])
        let renamed = Quicklink(name: "git", url: github.url)

        _ = editor.save(QuicklinkDraft(renamed), for: .existing(index: 0, original: github))

        XCTAssertEqual(editor.state, .editable([renamed, downloads]))
    }

    func test_should_keep_the_name_of_the_edited_quicklink_free() throws {
        let editor = try makeEditor(with: [github])

        let result = editor.save(QuicklinkDraft(github), for: .existing(index: 0, original: github))

        XCTAssertEqual(result, .saved)
    }

    func test_should_reject_a_name_that_another_quicklink_holds() throws {
        let editor = try makeEditor(with: [github, downloads])
        let draft = QuicklinkDraft(name: "dl", url: github.url, application: nil)

        let result = editor.save(draft, for: .existing(index: 0, original: github))

        XCTAssertEqual(result, .failed(.invalid(.duplicateName)))
    }

    func test_should_remove_a_quicklink_from_the_file() throws {
        let editor = try makeEditor(with: [github, downloads])

        _ = editor.remove(at: 0)

        XCTAssertEqual(editor.store.load(), .loaded([downloads]))
    }

    func test_should_refuse_to_write_over_a_file_that_fails_to_parse() throws {
        let store = try makeStore(contents: "[{")
        let editor = QuicklinkEditor(store: store)

        let result = editor.save(QuicklinkDraft(github), for: .new)

        XCTAssertEqual(result, .failed(.readOnly))
        XCTAssertEqual(try String(contentsOf: store.fileURL, encoding: .utf8), "[{")
    }

    func test_should_not_overwrite_a_hand_edit_made_after_the_load() throws {
        let editor = try makeEditor(with: [github])
        try editor.store.save([downloads])

        let result = editor.remove(at: 0)

        XCTAssertEqual(result, .failed(.fileChangedOnDisk))
        XCTAssertEqual(editor.state, .editable([downloads]))
    }

    func test_should_not_overwrite_a_file_broken_after_the_load() throws {
        let editor = try makeEditor(with: [github])
        try "[{".write(to: editor.store.fileURL, atomically: true, encoding: .utf8)

        _ = editor.remove(at: 0)

        guard case .readOnly = editor.state else { return XCTFail("expected read-only") }
    }

    func test_should_pick_up_a_hand_edit_on_reload() throws {
        let editor = try makeEditor(with: [github])
        try editor.store.save([downloads])

        editor.reload()

        XCTAssertEqual(editor.state, .editable([downloads]))
    }

    func test_should_refuse_to_edit_an_index_that_the_file_lacks() throws {
        let editor = try makeEditor(with: [github])

        let result = editor.save(
            QuicklinkDraft(downloads), for: .existing(index: 3, original: github))

        XCTAssertEqual(result, .failed(.editedQuicklinkMoved))
    }

    func test_should_refuse_to_remove_an_index_that_the_file_lacks() throws {
        let editor = try makeEditor(with: [github])

        XCTAssertEqual(editor.remove(at: 3), .failed(.fileChangedOnDisk))
    }

    func test_should_refuse_to_remove_from_a_file_that_fails_to_parse() throws {
        let editor = QuicklinkEditor(store: try makeStore(contents: "[{"))

        XCTAssertEqual(editor.remove(at: 0), .failed(.readOnly))
    }

    func test_should_report_a_failed_write() throws {
        let editor = try makeEditor(with: [github])
        let directory = editor.store.fileURL.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        addTeardownBlock {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: directory.path)
        }

        let result = editor.remove(at: 0)

        guard case .failed(.writeFailed) = result else { return XCTFail("\(result)") }
    }

    func test_should_have_no_error_message_after_a_save() {
        XCTAssertNil(QuicklinkEditResult.saved.errorMessage)
    }

    func test_should_explain_every_edit_error() {
        let errors: [QuicklinkEditError] = [
            .invalid(.emptyName), .readOnly, .fileChangedOnDisk, .editedQuicklinkMoved,
            .writeFailed("disk full"),
        ]

        let messages = errors.compactMap { QuicklinkEditResult.failed($0).errorMessage }

        XCTAssertEqual(Set(messages).count, errors.count)
    }

    // A hand edit that inserted a quicklink before the edited one moved it,
    // and a second Save in the same sheet replaced its new neighbor.
    func test_should_not_replace_another_quicklink_after_a_hand_insert() throws {
        let editor = try makeEditor(with: [github, downloads])
        let renamed = QuicklinkDraft(name: "dd", url: downloads.url, application: nil)
        let target = QuicklinkEditTarget.existing(index: 1, original: downloads)
        let inserted = Quicklink(name: "new", url: "https://example.com")
        try editor.store.save([inserted, github, downloads])
        _ = editor.save(renamed, for: target)

        let retryResult = editor.save(renamed, for: target)

        XCTAssertEqual(retryResult, .failed(.editedQuicklinkMoved))
    }

    func test_should_show_the_error_of_a_failed_remove() throws {
        let editor = try makeEditor(with: [github])
        try editor.store.save([downloads])

        _ = editor.remove(at: 0)

        XCTAssertNotNil(editor.removeErrorMessage)
    }

    func test_should_clear_the_remove_error_after_a_save() throws {
        let editor = try makeEditor(with: [github])
        try editor.store.save([downloads])
        _ = editor.remove(at: 0)

        _ = editor.save(QuicklinkDraft(github), for: .new)

        XCTAssertNil(editor.removeErrorMessage)
    }

    func test_should_clear_the_remove_error_on_reload() throws {
        let editor = try makeEditor(with: [github])
        try editor.store.save([downloads])
        _ = editor.remove(at: 0)

        editor.reload()

        XCTAssertNil(editor.removeErrorMessage)
    }
}
