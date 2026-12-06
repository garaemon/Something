import CoverageReportCore
import Testing

private let sampleSummary = CoverageSummary(targets: [
    TargetCoverage(
        name: "Something.app",
        lineCoverage: 0.75,
        coveredLines: 6,
        executableLines: 8,
        files: [
            FileCoverage(name: "B.swift", lineCoverage: 1, coveredLines: 4, executableLines: 4),
            FileCoverage(name: "C.swift", lineCoverage: 0.5, coveredLines: 1, executableLines: 2),
            FileCoverage(name: "A.swift", lineCoverage: 0.5, coveredLines: 1, executableLines: 2),
        ]
    )
])

private let fileTable = """

    <details>
    <summary>Coverage by file</summary>

    | File | Coverage | Covered lines |
    | --- | ---: | ---: |
    | A.swift | 50.0% | 1 / 2 |
    | C.swift | 50.0% | 1 / 2 |
    | B.swift | 100.0% | 4 / 4 |

    </details>

    """

@Test(arguments: [
    (0.0, "0.0%"),
    (0.09, "9.0%"),
    (0.83959322033898309, "84.0%"),
    (0.12345, "12.3%"),
    (0.1236, "12.4%"),
    (1.0, "100.0%"),
])
func should_round_share_to_one_decimal_place(share: Double, expected: String) {
    #expect(formatRoundedPercent(share) == expected)
}

@Test func should_truncate_changed_lines_percent() {
    #expect(formatTruncatedPercent(covered: 3999, executable: 5000) == "79.9%")
}

@Test func should_render_totals_and_file_table_without_changed_lines() {
    let markdown = renderReport(summary: sampleSummary, changedLines: nil)

    #expect(
        markdown == """
            ## Unit Test Coverage

            **Something.app**: 75.0% (6 / 8 lines)

            """ + fileTable
    )
}

@Test func should_render_changed_lines_with_uncovered_ignored_and_verdict() throws {
    let report = ChangedLinesReport(
        summaries: [
            FileChangeSummary(
                path: repositoryPath("Something/A.swift"),
                coveredLineCount: 1,
                executableLineCount: 3,
                uncoveredLines: [3, 4]
            ),
            FileChangeSummary(
                path: repositoryPath("Something/B.swift"),
                coveredLineCount: 2,
                executableLineCount: 2,
                uncoveredLines: []
            ),
        ],
        ignoredPaths: [
            repositoryPath("Something/A+Live.swift"),
            repositoryPath("Something/WindowRaiser.swift"),
        ],
        minimum: try #require(MinimumPercent(parsing: "80"))
    )

    let markdown = renderReport(summary: sampleSummary, changedLines: report)

    #expect(
        markdown == """
            ## Unit Test Coverage

            **Something.app**: 75.0% (6 / 8 lines)

            **Changed lines**: 60.0% (3 / 5 lines)

            <details>
            <summary>Uncovered changed lines</summary>

            | File | Lines |
            | --- | --- |
            | Something/A.swift | 3-4 |

            </details>

            Not counted (`.coverage-ignore`): `Something/A+Live.swift`, `Something/WindowRaiser.swift`

            :x: Below the minimum of 80% for the changed lines.

            """ + fileTable
    )
}

@Test func should_render_no_executable_changed_lines_with_minimum() throws {
    let report = ChangedLinesReport(
        summaries: [],
        ignoredPaths: [],
        minimum: try #require(MinimumPercent(parsing: "80"))
    )

    let markdown = renderReport(summary: sampleSummary, changedLines: report)

    #expect(
        markdown == """
            ## Unit Test Coverage

            **Something.app**: 75.0% (6 / 8 lines)

            **Changed lines**: no executable lines changed

            :white_check_mark: No counted changed lines to check against the minimum of 80%.

            """ + fileTable
    )
}

@Test func should_render_met_minimum_without_uncovered_table() throws {
    let report = ChangedLinesReport(
        summaries: [
            FileChangeSummary(
                path: repositoryPath("Something/B.swift"),
                coveredLineCount: 2,
                executableLineCount: 2,
                uncoveredLines: []
            )
        ],
        ignoredPaths: [],
        minimum: try #require(MinimumPercent(parsing: "80"))
    )

    let markdown = renderReport(summary: sampleSummary, changedLines: report)

    #expect(
        markdown == """
            ## Unit Test Coverage

            **Something.app**: 75.0% (6 / 8 lines)

            **Changed lines**: 100.0% (2 / 2 lines)

            :white_check_mark: Meets the minimum of 80% for the changed lines.

            """ + fileTable
    )
}
