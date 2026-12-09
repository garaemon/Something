import XCTest

@testable import Something

final class EmojiCatalogTests: XCTestCase {
    func test_should_parse_the_fields_of_each_line() {
        let emojis = EmojiCatalog.parse(
            "😀\tgrinning face\tにっこり笑う\tsmile | 笑顔\n❤️\tred heart\t\t\n"
        )

        XCTAssertEqual(
            emojis,
            [
                Emoji(
                    text: "😀",
                    name: "grinning face",
                    japaneseName: "にっこり笑う",
                    keywords: ["smile", "笑顔"]
                ),
                Emoji(text: "❤️", name: "red heart", japaneseName: "", keywords: []),
            ]
        )
    }

    func test_should_skip_a_line_without_a_name() {
        XCTAssertEqual(EmojiCatalog.parse("😀\n\t\n😀\t\tにっこり\n"), [])
    }

    func test_should_bundle_the_catalog_with_the_app() {
        let emojis = EmojiCatalog.loadBundled(from: Bundle(for: AppDelegate.self))

        XCTAssertGreaterThan(emojis.count, 1_000)
        XCTAssertEqual(emojis.first?.text, "😀")
        XCTAssertTrue(emojis.contains { $0.text == "🇯🇵" })
    }

    func test_should_load_nothing_from_a_bundle_without_the_catalog() {
        XCTAssertEqual(EmojiCatalog.loadBundled(from: Bundle(for: EmojiCatalogTests.self)), [])
    }
}

final class EmojiIndexTests: XCTestCase {
    private let index = EmojiIndex([
        Emoji(text: "😍", name: "smiling face with heart-eyes", japaneseName: "目がハート", keywords: ["love"]),
        Emoji(text: "💔", name: "broken heart", japaneseName: "失恋", keywords: ["break"]),
        Emoji(text: "❤️", name: "red heart", japaneseName: "赤いハート", keywords: ["love"]),
        Emoji(text: "🫶", name: "heart hands", japaneseName: "ハートの手", keywords: ["love"]),
        Emoji(text: "💌", name: "love letter", japaneseName: "ラブレター", keywords: ["heart", "mail"]),
        Emoji(text: "👍", name: "thumbs up", japaneseName: "サムズアップ", keywords: ["+1", "いいね"]),
    ])

    private func search(_ query: String, limit: Int = 50) -> [String] {
        index.search(query, limit: limit).map(\.text)
    }

    func test_should_rank_name_words_then_names_then_keywords() {
        XCTAssertEqual(search("heart"), ["😍", "💔", "❤️", "🫶", "💌"])
    }

    func test_should_rank_an_exact_name_first() {
        XCTAssertEqual(search("Red Heart"), ["❤️"])
        XCTAssertEqual(search("heart hands"), ["🫶"])
        XCTAssertEqual(search("ハートの手"), ["🫶"])
        XCTAssertEqual(search("hands heart"), ["🫶"])
        XCTAssertEqual(search("love letter"), ["💌"])
    }

    func test_should_match_every_pattern_ignoring_case() {
        XCTAssertEqual(search("RED heart"), ["❤️"])
        XCTAssertEqual(search("heart break"), ["💔"])
        XCTAssertEqual(search("heart mail"), ["💌"])
    }

    func test_should_match_japanese_names_and_keywords() {
        XCTAssertEqual(search("ハート"), ["🫶", "😍", "❤️"])
        XCTAssertEqual(search("いいね"), ["👍"])
        XCTAssertEqual(search("+1"), ["👍"])
    }

    func test_should_match_hiragana_against_katakana() {
        XCTAssertEqual(search("はーと"), search("ハート"))
        XCTAssertEqual(search("さむず"), ["👍"])
    }

    func test_should_list_the_catalog_in_order_for_an_empty_query() {
        XCTAssertEqual(search("  ", limit: 2), ["😍", "💔"])
    }

    func test_should_list_at_most_the_limit() {
        XCTAssertEqual(search("heart", limit: 2), ["😍", "💔"])
        XCTAssertEqual(search("love"), ["💌", "😍", "❤️", "🫶"])
    }

    func test_should_fold_hiragana_to_katakana_only() {
        XCTAssertEqual(EmojiIndex.foldingKana("はーとabcゔ漢"), "ハートabcヴ漢")
    }
}

@MainActor
final class EmojiSourceTests: XCTestCase {
    private let emojis = [
        Emoji(text: "😀", name: "grinning face", japaneseName: "にっこり笑う", keywords: ["smile"]),
        Emoji(text: "©️", name: "copyright", japaneseName: "", keywords: []),
    ]

    private func makeSource(
        pasteEmoji: @escaping (String) -> Void = { _ in },
        copyEmoji: @escaping (String) -> Void = { _ in }
    ) -> EmojiSource {
        EmojiSource(index: EmojiIndex(emojis), pasteEmoji: pasteEmoji, copyEmoji: copyEmoji)
    }

    func test_should_read_the_text_after_the_keyword_or_the_prefix() {
        XCTAssertEqual(EmojiSource.extractSearchText(from: "emoji smile"), "smile")
        XCTAssertEqual(EmojiSource.extractSearchText(from: "Emoji  red   heart "), "red heart")
        XCTAssertEqual(EmojiSource.extractSearchText(from: ":smile"), "smile")
        XCTAssertEqual(EmojiSource.extractSearchText(from: " :smile:"), "smile")
        XCTAssertEqual(EmojiSource.extractSearchText(from: ": red  heart"), "red heart")
        XCTAssertEqual(EmojiSource.extractSearchText(from: ":"), "")
        XCTAssertEqual(EmojiSource.extractSearchText(from: "emoji"), "")
    }

    func test_should_list_nothing_without_the_keyword_or_the_prefix() {
        XCTAssertNil(EmojiSource.extractSearchText(from: "smile"))
        XCTAssertNil(EmojiSource.extractSearchText(from: "emojis"))
        XCTAssertNil(EmojiSource.extractSearchText(from: "a:b"))
        XCTAssertTrue(makeSource().makeCandidates(matching: "grinning").isEmpty)
    }

    func test_should_list_the_matching_emoji_with_both_names() {
        let candidates = makeSource().makeCandidates(matching: ":smile")

        XCTAssertEqual(candidates.map(\.name), ["grinning face — にっこり笑う"])
        XCTAssertEqual(candidates.first?.icon, .emoji("😀"))
        XCTAssertEqual(candidates.first?.kind, .emoji)
    }

    func test_should_show_the_english_name_alone_without_a_japanese_one() {
        let candidates = makeSource().makeCandidates(matching: "emoji copyright")

        XCTAssertEqual(candidates.map(\.name), ["copyright"])
    }

    func test_should_list_the_catalog_for_the_prefix_alone() {
        XCTAssertEqual(makeSource().makeCandidates(matching: ":").count, 2)
    }

    func test_should_paste_on_the_default_action_and_copy_on_the_second() throws {
        var pastedTexts: [String] = []
        var copiedTexts: [String] = []
        let source = makeSource(
            pasteEmoji: { pastedTexts.append($0) },
            copyEmoji: { copiedTexts.append($0) }
        )

        let candidate = try XCTUnwrap(source.makeCandidates(matching: ":grin").first)
        XCTAssertEqual(candidate.actions.map(\.title), ["Paste", "Copy"])
        candidate.defaultAction?.perform()
        candidate.actions[1].perform()

        XCTAssertEqual(pastedTexts, ["😀"])
        XCTAssertEqual(copiedTexts, ["😀"])
    }

    func test_should_rank_the_emoji_above_web_searches() {
        let viewModel = LauncherViewModel(sources: [
            makeSource(),
            WebSearchSource(engines: [.google], openURL: { _ in }),
        ])
        viewModel.query = ":smile"

        XCTAssertEqual(viewModel.selectedCandidate?.kind, .emoji)
    }
}
