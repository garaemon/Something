import XCTest

@testable import Something

@MainActor
final class AICommandClipboardTests: XCTestCase {
    private struct RunRecord: Equatable {
        let keyword: String
        let input: AICommandInput
    }

    private func makeSource(
        match: AICommandMatch = .shortcut,
        selectedText: String? = nil,
        clipboardText: String? = "i has a pen",
        onClipboardRead: @escaping () -> Void = {},
        runCommand: @escaping (AICommand, AICommandInput) -> Void = { _, _ in }
    ) -> AICommandSource {
        AICommandSource(
            commands: [AICommand.proofreadEnglish],
            match: match,
            selectedText: selectedText,
            readClipboardText: {
                onClipboardRead()
                return clipboardText
            },
            runCommand: runCommand
        )
    }

    func test_should_list_the_clipboard_for_the_keyword_alone_without_a_selection() {
        let candidates = makeSource().makeCandidates(matching: "proofread ")

        XCTAssertEqual(candidates.map(\.name), ["Proofread English (Clipboard): i has a pen"])
    }

    func test_should_run_the_command_on_the_clipboard_text() {
        var records: [RunRecord] = []
        let source = makeSource(runCommand: { records.append(RunRecord(keyword: $0.keyword, input: $1)) })

        source.makeCandidates(matching: "proofread ").first?.actions.first?.perform()

        XCTAssertEqual(records, [RunRecord(keyword: "proofread", input: .clipboard("i has a pen"))])
    }

    func test_should_prefer_the_selection_over_the_clipboard() {
        let source = makeSource(selectedText: "she go home")

        XCTAssertEqual(source.makeCandidates(matching: "proofread ").map(\.name), ["Proofread English: she go home"])
    }

    func test_should_prefer_the_clipboard_over_a_blank_selection() {
        let source = makeSource(selectedText: "  \n")

        XCTAssertEqual(
            source.makeCandidates(matching: "proofread ").map(\.name),
            ["Proofread English (Clipboard): i has a pen"]
        )
    }

    func test_should_list_nothing_for_the_keyword_alone_with_a_blank_clipboard() {
        XCTAssertTrue(makeSource(clipboardText: " \n").makeCandidates(matching: "proofread ").isEmpty)
    }

    func test_should_prefer_the_typed_text_over_the_clipboard() {
        let source = makeSource()

        XCTAssertEqual(source.makeCandidates(matching: "proofread she go home").map(\.name), ["Proofread English: she go home"])
    }

    func test_should_not_list_the_clipboard_for_a_title_match() {
        XCTAssertTrue(makeSource(match: .title).makeCandidates(matching: "proofread ").isEmpty)
    }

    func test_should_not_read_the_clipboard_for_other_queries() {
        var readCount = 0
        let source = makeSource(onClipboardRead: { readCount += 1 })

        _ = source.makeCandidates(matching: "safari")

        XCTAssertEqual(readCount, 0)
    }

    func test_should_not_read_the_clipboard_before_a_space_follows_the_keyword() {
        var readCount = 0
        let source = makeSource(onClipboardRead: { readCount += 1 })

        _ = source.makeCandidates(matching: "proofread")

        XCTAssertEqual(readCount, 0)
    }

    func test_should_give_the_clipboard_row_an_identifier_without_its_text() throws {
        let source = makeSource(clipboardText: "i has a pen")
        let otherSource = makeSource(clipboardText: "she go home")

        let identifier = try XCTUnwrap(source.makeCandidates(matching: "proofread ").first?.id)
        let otherIdentifier = try XCTUnwrap(otherSource.makeCandidates(matching: "proofread ").first?.id)

        XCTAssertEqual(identifier, otherIdentifier)
    }

    func test_should_not_read_the_clipboard_for_title_matches() {
        var readCount = 0
        let source = makeSource(match: .title, onClipboardRead: { readCount += 1 })

        _ = source.makeCandidates(matching: "proofread ")

        XCTAssertEqual(readCount, 0)
    }

    func test_should_read_the_clipboard_once_for_repeated_listings() {
        var readCount = 0
        let source = AICommandSource(
            commands: [AICommand.proofreadEnglish],
            match: .shortcut,
            selectedText: nil,
            readClipboardText: AICommandSource.cacheFirstRead(of: {
                readCount += 1
                return "i has a pen"
            }),
            runCommand: { _, _ in }
        )

        _ = source.makeCandidates(matching: "proofread ")
        _ = source.makeCandidates(matching: "proofread ")

        XCTAssertEqual(readCount, 1)
    }

    func test_should_not_read_an_empty_clipboard_again() {
        var readCount = 0
        let readClipboardText = AICommandSource.cacheFirstRead(of: {
            readCount += 1
            return nil
        })

        _ = readClipboardText()
        _ = readClipboardText()

        XCTAssertEqual(readCount, 1)
    }

    func test_should_cut_the_preview_of_a_long_clipboard() throws {
        let longText = "  first\n\n" + String(repeating: "word ", count: 10_000)

        let name = try XCTUnwrap(makeSource(clipboardText: longText).makeCandidates(matching: "proofread ").first?.name)

        let collapsedText = "first " + String(repeating: "word ", count: 20)
        let expectedPreview = collapsedText.prefix(AICommandSource.maximumPreviewLength) + "…"
        XCTAssertEqual(name, "Proofread English (Clipboard): " + expectedPreview)
    }

    func test_should_copy_instead_of_paste_for_the_clipboard() {
        let actions = AICommand.proofreadEnglish.makeResultActions(for: .clipboard("i has a pen"))

        XCTAssertEqual(actions, [.copy, .explainChanges])
    }

    func test_should_show_the_trimmed_clipboard_above_the_answer() {
        XCTAssertEqual(AICommandInput.clipboard(" i has a pen\n").panelSourceText, "i has a pen")
    }
}
