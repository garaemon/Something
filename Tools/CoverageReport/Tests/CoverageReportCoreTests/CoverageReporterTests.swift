import CoverageReportCore
import Foundation
import Testing

private struct FakeDataSourceFailure: Error {}

private struct FakeCoverageDataSource: CoverageDataSource {
    var summary = CoverageSummary(targets: [])
    var changedFiles: [ChangedFile] = []
    var ignoreList = CoverageIgnoreList(globs: [])
    var coveredPaths: Set<RepositoryPath> = []
    var lineCoverageByPath: [RepositoryPath: [LineCoverage]] = [:]
    var isChangedFilesFailing = false

    func loadCoverageSummary() throws -> CoverageSummary { summary }

    func loadChangedFiles(baseRef: String) throws -> [ChangedFile] {
        if isChangedFilesFailing {
            throw FakeDataSourceFailure()
        }
        return changedFiles
    }

    func loadIgnoreList() throws -> CoverageIgnoreList { ignoreList }

    func listCoveredPaths() throws -> Set<RepositoryPath> { coveredPaths }

    func loadLineCoverage(path: RepositoryPath) throws -> [LineCoverage] {
        lineCoverageByPath[path] ?? []
    }
}

private let uncoveredLine = LineCoverage(line: 1, isExecutable: true, executionCount: 0)
private let coveredLine = LineCoverage(line: 1, isExecutable: true, executionCount: 2)

private func makeOptions(minimum: String?) -> ReportOptions {
    ReportOptions(
        resultBundle: URL(fileURLWithPath: "/work/build/Test.xcresult"),
        changedLinesRequest: .measure(
            baseRef: "origin/main",
            minimum: minimum.flatMap(MinimumPercent.init(parsing:))
        )
    )
}

@Test func should_succeed_without_changed_lines_request() throws {
    let options = ReportOptions(
        resultBundle: URL(fileURLWithPath: "/work/build/Test.xcresult"),
        changedLinesRequest: .skip
    )
    let dataSource = FakeCoverageDataSource(isChangedFilesFailing: true)

    let outcome = try makeReport(options: options, dataSource: dataSource)

    #expect(outcome.exitStatus == .success)
}

@Test func should_exit_below_minimum_when_changed_lines_are_uncovered() throws {
    let dataSource = FakeCoverageDataSource(
        changedFiles: [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [1])],
        coveredPaths: [repositoryPath("Something/A.swift")],
        lineCoverageByPath: [repositoryPath("Something/A.swift"): [uncoveredLine]]
    )

    let outcome = try makeReport(options: makeOptions(minimum: "80"), dataSource: dataSource)

    #expect(outcome.exitStatus == .belowMinimum)
}

@Test func should_succeed_when_changed_lines_are_covered() throws {
    let dataSource = FakeCoverageDataSource(
        changedFiles: [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [1])],
        coveredPaths: [repositoryPath("Something/A.swift")],
        lineCoverageByPath: [repositoryPath("Something/A.swift"): [coveredLine]]
    )

    let outcome = try makeReport(options: makeOptions(minimum: "80"), dataSource: dataSource)

    #expect(outcome.exitStatus == .success)
}

@Test func should_succeed_below_share_without_minimum() throws {
    let dataSource = FakeCoverageDataSource(
        changedFiles: [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [1])],
        coveredPaths: [repositoryPath("Something/A.swift")],
        lineCoverageByPath: [repositoryPath("Something/A.swift"): [uncoveredLine]]
    )

    let outcome = try makeReport(options: makeOptions(minimum: nil), dataSource: dataSource)

    #expect(outcome.exitStatus == .success)
}

@Test func should_not_count_ignored_file() throws {
    let dataSource = FakeCoverageDataSource(
        changedFiles: [ChangedFile(path: repositoryPath("Something/A+Live.swift"), lines: [1])],
        ignoreList: CoverageIgnoreList(globs: ["Something/*+Live.swift"]),
        coveredPaths: [repositoryPath("Something/A+Live.swift")],
        lineCoverageByPath: [repositoryPath("Something/A+Live.swift"): [uncoveredLine]]
    )

    let outcome = try makeReport(options: makeOptions(minimum: "80"), dataSource: dataSource)

    #expect(outcome.exitStatus == .success)
}

@Test func should_list_ignored_file_by_name() throws {
    let dataSource = FakeCoverageDataSource(
        changedFiles: [ChangedFile(path: repositoryPath("Something/A+Live.swift"), lines: [1])],
        ignoreList: CoverageIgnoreList(globs: ["Something/*+Live.swift"])
    )

    let outcome = try makeReport(options: makeOptions(minimum: nil), dataSource: dataSource)

    #expect(outcome.markdown.contains("Not counted (`.coverage-ignore`): `Something/A+Live.swift`"))
}

@Test func should_warn_about_swift_file_missing_from_result_bundle() throws {
    let dataSource = FakeCoverageDataSource(
        changedFiles: [ChangedFile(path: repositoryPath("Something/New.swift"), lines: [1])]
    )

    let outcome = try makeReport(options: makeOptions(minimum: nil), dataSource: dataSource)

    #expect(
        outcome.warnings == [
            "warning: Something/New.swift is not in the result bundle; skipping it"
        ]
    )
}

@Test func should_skip_header_missing_from_result_bundle_silently() throws {
    let dataSource = FakeCoverageDataSource(
        changedFiles: [
            ChangedFile(path: repositoryPath("Something/Something-Bridging-Header.h"), lines: [1])
        ]
    )

    let outcome = try makeReport(options: makeOptions(minimum: nil), dataSource: dataSource)

    #expect(outcome.warnings.isEmpty)
}

@Test func should_throw_when_data_source_fails() {
    let dataSource = FakeCoverageDataSource(isChangedFilesFailing: true)

    #expect(throws: FakeDataSourceFailure.self) {
        try makeReport(options: makeOptions(minimum: nil), dataSource: dataSource)
    }
}
