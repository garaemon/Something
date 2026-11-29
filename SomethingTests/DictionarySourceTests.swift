import XCTest

@testable import Something

@MainActor
final class DictionarySourceTests: XCTestCase {
    private func makeSource(
        selectedText: String? = nil,
        lookUp: @escaping (String) -> Void = { _ in },
        openURL: @escaping (URL) -> Void = { _ in }
    ) -> DictionarySource {
        DictionarySource(selectedText: selectedText, lookUp: lookUp, openURL: openURL)
    }

    func test_should_list_nothing_without_the_prefix() {
        XCTAssertTrue(makeSource().makeCandidates(matching: "serendipity").isEmpty)
        XCTAssertTrue(makeSource().makeCandidates(matching: "docs").isEmpty)
    }

    func test_should_list_a_lookup_for_the_word_after_the_prefix() {
        let candidates = makeSource().makeCandidates(matching: "d serendipity")

        XCTAssertEqual(candidates.map(\.name), ["Look up: serendipity"])
        XCTAssertEqual(candidates.first?.kind, .dictionary)
    }

    func test_should_accept_an_uppercase_prefix_and_a_phrase() {
        let candidates = makeSource().makeCandidates(matching: "D  look   up ")

        XCTAssertEqual(candidates.map(\.name), ["Look up: look up"])
    }

    func test_should_look_up_the_selection_for_the_prefix_alone() {
        let source = makeSource(selectedText: " serendipity\n")

        let candidates = source.makeCandidates(matching: "d")

        XCTAssertEqual(candidates.map(\.name), ["Look up selection: serendipity"])
    }

    func test_should_prefer_the_typed_word_to_the_selection() {
        let source = makeSource(selectedText: "chance")

        let candidates = source.makeCandidates(matching: "d serendipity")

        XCTAssertEqual(candidates.map(\.name), ["Look up: serendipity"])
    }

    func test_should_list_nothing_for_the_prefix_alone_without_a_selection() {
        XCTAssertTrue(makeSource().makeCandidates(matching: "d ").isEmpty)
        XCTAssertTrue(makeSource(selectedText: "  ").makeCandidates(matching: "d").isEmpty)
    }

    func test_should_look_up_the_word_on_the_default_action_only() {
        var lookedUpWords: [String] = []
        let source = makeSource(lookUp: { lookedUpWords.append($0) })

        let candidates = source.makeCandidates(matching: "d 偶然")
        XCTAssertTrue(lookedUpWords.isEmpty)
        candidates.first?.defaultAction?.perform()

        XCTAssertEqual(lookedUpWords, ["偶然"])
    }

    func test_should_open_the_word_in_dictionary_app_as_the_second_action() throws {
        var openedURLs: [URL] = []
        let source = makeSource(openURL: { openedURLs.append($0) })

        let candidate = try XCTUnwrap(source.makeCandidates(matching: "d serendipity").first)
        XCTAssertEqual(candidate.actions.map(\.title), ["Look Up", "Open in Dictionary"])
        candidate.actions[1].perform()

        XCTAssertEqual(openedURLs.map(\.absoluteString), ["dict://serendipity"])
    }

    func test_should_percent_encode_the_dictionary_app_url() {
        XCTAssertEqual(
            DictionaryLookup.makeDictionaryAppURL(for: "look up")?.absoluteString,
            "dict://look%20up"
        )
        XCTAssertEqual(
            DictionaryLookup.makeDictionaryAppURL(for: "猫")?.absoluteString,
            "dict://%E7%8C%AB"
        )
    }

    func test_should_rank_the_lookup_above_web_searches() {
        let viewModel = LauncherViewModel(sources: [
            makeSource(),
            WebSearchSource(engines: [.google], openURL: { _ in }),
        ])

        viewModel.query = "d serendipity"

        XCTAssertEqual(viewModel.selectedCandidate?.kind, .dictionary)
    }
}

@MainActor
final class DictionaryLookupTests: XCTestCase {
    private func makeLookup(
        provider: FakeLLMProvider,
        copyText: @escaping (String) -> Void = { _ in },
        openURL: @escaping (URL) -> Void = { _ in }
    ) -> DictionaryLookup {
        DictionaryLookup(provider: provider, copyText: copyText, openURL: openURL)
    }

    private func makeViewModel() -> LauncherViewModel {
        LauncherViewModel(sources: [])
    }

    func test_should_send_the_dictionary_prompt_for_the_word() {
        let provider = FakeLLMProvider(chunks: [])

        makeLookup(provider: provider).show(word: "serendipity", in: makeViewModel())

        XCTAssertEqual(provider.prompts, [DictionaryPrompt.make(word: "serendipity")])
    }

    func test_should_stream_the_answer_into_the_result_panel() async {
        let provider = FakeLLMProvider(chunks: ["偶然の幸運\n", "名詞"])
        let viewModel = makeViewModel()

        makeLookup(provider: provider).show(word: "serendipity", in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()

        XCTAssertEqual(viewModel.resultPanel?.title, "Dictionary: serendipity")
        XCTAssertEqual(viewModel.resultPanel?.state, .finished("偶然の幸運\n名詞"))
    }

    func test_should_copy_the_translation_as_the_default_action() async {
        var copiedTexts: [String] = []
        let provider = FakeLLMProvider(chunks: ["偶然の幸運\n", "名詞: 思わぬ発見"])
        let viewModel = makeViewModel()
        let lookup = makeLookup(provider: provider, copyText: { copiedTexts.append($0) })

        lookup.show(word: "serendipity", in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()
        let didRun = viewModel.resultPanel?.performDefaultAction()

        XCTAssertEqual(didRun, true)
        XCTAssertEqual(copiedTexts, ["偶然の幸運"])
    }

    func test_should_offer_copy_translation_then_open_in_dictionary() {
        var openedURLs: [URL] = []
        let lookup = makeLookup(
            provider: FakeLLMProvider(chunks: []),
            openURL: { openedURLs.append($0) }
        )

        let actions = lookup.makeActions(word: "serendipity")
        XCTAssertEqual(actions.map(\.title), ["Copy Translation", "Open in Dictionary"])
        actions[1].perform("entry")

        XCTAssertEqual(openedURLs.map(\.absoluteString), ["dict://serendipity"])
    }

    func test_should_show_a_provider_error_in_the_result_panel() async {
        let viewModel = makeViewModel()
        let failingLookup = DictionaryLookup(
            provider: FailingLLMProvider(error: .missingModel),
            copyText: { _ in },
            openURL: { _ in }
        )

        failingLookup.show(word: "serendipity", in: viewModel)
        await viewModel.resultPanel?.waitUntilDone()

        XCTAssertEqual(
            viewModel.resultPanel?.state,
            .failed("Choose a language model in Settings.")
        )
    }
}

/// Records the prompts and answers each one with fixed chunks.
private final class FakeLLMProvider: LLMProvider, @unchecked Sendable {
    private(set) var prompts: [String] = []
    private let chunks: [String]

    init(chunks: [String]) {
        self.chunks = chunks
    }

    func streamCompletion(prompt: String) -> AsyncThrowingStream<String, Error> {
        prompts.append(prompt)
        let answerChunks = self.chunks
        return AsyncThrowingStream { continuation in
            answerChunks.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }
}
