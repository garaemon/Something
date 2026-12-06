import CoverageReportCore
import Testing

@Test func should_skip_comments_and_empty_lines() {
    let ignoreList = CoverageIgnoreList(
        parsing: """
            # Sources that drive the real system.

            Something/*+Live.swift
            Something/WindowRaiser.swift
            """
    )

    #expect(ignoreList.globs == ["Something/*+Live.swift", "Something/WindowRaiser.swift"])
}

@Test func should_match_exact_path() {
    let ignoreList = CoverageIgnoreList(globs: ["Something/WindowRaiser.swift"])

    #expect(ignoreList.contains(path: repositoryPath("Something/WindowRaiser.swift")))
}

@Test func should_match_star_across_slash() {
    let ignoreList = CoverageIgnoreList(globs: ["Something/*+Live.swift"])

    #expect(ignoreList.contains(path: repositoryPath("Something/Sub/Paste+Live.swift")))
}

@Test func should_not_match_other_path() {
    let ignoreList = CoverageIgnoreList(globs: ["Something/*+Live.swift"])

    #expect(!ignoreList.contains(path: repositoryPath("Something/PasteBackPerformer.swift")))
}

@Test func should_not_match_prefix_of_path() {
    let ignoreList = CoverageIgnoreList(globs: ["Something/A.swift"])

    #expect(!ignoreList.contains(path: repositoryPath("Something/A.swiftx")))
}

@Test func should_match_nothing_without_globs() {
    #expect(!CoverageIgnoreList(globs: []).contains(path: repositoryPath("Something/A.swift")))
}

@Test func should_trim_whitespace_and_carriage_returns() {
    let ignoreList = CoverageIgnoreList(
        parsing: "Something/A.swift \r\n  # A comment after spaces.\r\n\t\r\nSomething/B.swift\r\n"
    )

    #expect(ignoreList.globs == ["Something/A.swift", "Something/B.swift"])
}
