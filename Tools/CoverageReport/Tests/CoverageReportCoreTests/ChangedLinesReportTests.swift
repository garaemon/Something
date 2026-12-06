import CoverageReportCore
import Testing

private let sampleLineCoverage = [
    LineCoverage(line: 1, isExecutable: false, executionCount: nil),
    LineCoverage(line: 2, isExecutable: true, executionCount: 3),
    LineCoverage(line: 3, isExecutable: true, executionCount: 0),
    LineCoverage(line: 4, isExecutable: true, executionCount: 0),
    LineCoverage(line: 5, isExecutable: true, executionCount: 1),
]

private func makeSummary(
    path: RepositoryPath = repositoryPath("Something/A.swift"),
    covered: Int,
    executable: Int
)
    -> FileChangeSummary
{
    FileChangeSummary(
        path: path,
        coveredLineCount: covered,
        executableLineCount: executable,
        uncoveredLines: []
    )
}

@Test func should_count_only_changed_executable_lines() {
    let summary = summarizeChangedLines(
        path: repositoryPath("Something/A.swift"),
        changedLines: [1, 2, 3, 4],
        lineCoverage: sampleLineCoverage
    )

    #expect(
        summary
            == FileChangeSummary(
                path: repositoryPath("Something/A.swift"),
                coveredLineCount: 1,
                executableLineCount: 3,
                uncoveredLines: [3, 4]
            )
    )
}

@Test func should_return_nil_when_no_changed_line_is_executable() {
    let summary = summarizeChangedLines(
        path: repositoryPath("Something/A.swift"),
        changedLines: [1],
        lineCoverage: sampleLineCoverage
    )

    #expect(summary == nil)
}

@Test func should_format_single_lines_and_ranges() {
    #expect(formatLineRanges([3, 5, 6, 7, 10]) == "3, 5-7, 10")
}

@Test func should_format_no_lines_as_empty() {
    #expect(formatLineRanges([]).isEmpty)
}

@Test func should_not_judge_without_minimum() {
    let report = ChangedLinesReport(
        summaries: [makeSummary(covered: 0, executable: 1)],
        ignoredPaths: [],
        minimum: nil
    )

    #expect(evaluateMinimum(of: report) == .notRequested)
}

@Test func should_report_no_counted_lines_against_minimum() throws {
    let minimum = try #require(MinimumPercent(parsing: "80"))
    let report = ChangedLinesReport(summaries: [], ignoredPaths: [], minimum: minimum)

    #expect(evaluateMinimum(of: report) == .noCountedLines(minimum))
}

@Test func should_meet_minimum_at_exact_share() throws {
    let minimum = try #require(MinimumPercent(parsing: "80"))
    let report = ChangedLinesReport(
        summaries: [
            makeSummary(path: repositoryPath("Something/A.swift"), covered: 3, executable: 4),
            makeSummary(path: repositoryPath("Something/B.swift"), covered: 1, executable: 1),
        ],
        ignoredPaths: [],
        minimum: minimum
    )

    #expect(evaluateMinimum(of: report) == .meets(minimum))
}

@Test func should_fall_below_minimum_just_under_share() throws {
    let minimum = try #require(MinimumPercent(parsing: "80"))
    let report = ChangedLinesReport(
        summaries: [makeSummary(covered: 3999, executable: 5000)],
        ignoredPaths: [],
        minimum: minimum
    )

    #expect(evaluateMinimum(of: report) == .below(minimum))
}
