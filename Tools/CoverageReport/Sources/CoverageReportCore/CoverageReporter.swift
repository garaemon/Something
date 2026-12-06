import Foundation

/// The status that `coverage-report` exits with.
public enum ReportExitStatus: Int32, Sendable {
    case success = 0
    case failure = 1
    case usage = 2
    /// The changed lines fall below the minimum. CI checks this value.
    case belowMinimum = 3
}

/// Where the reporter reads the coverage and the changes from. Paths are relative to the
/// repository root.
public protocol CoverageDataSource {
    func loadCoverageSummary() throws -> CoverageSummary
    /// Returns the files that the working tree adds or changes since the merge base with
    /// `baseRef`, limited to the counted source directory.
    func loadChangedFiles(baseRef: String) throws -> [ChangedFile]
    func loadIgnoreList() throws -> CoverageIgnoreList
    /// Returns the sources that the result bundle holds line coverage for.
    func listCoveredPaths() throws -> Set<String>
    func loadLineCoverage(path: String) throws -> [LineCoverage]
}

/// The rendered report, the warnings for standard error, and the status to exit with.
public struct ReportOutcome: Equatable, Sendable {
    public let markdown: String
    public let warnings: [String]
    public let exitStatus: ReportExitStatus

    public init(markdown: String, warnings: [String], exitStatus: ReportExitStatus) {
        self.markdown = markdown
        self.warnings = warnings
        self.exitStatus = exitStatus
    }
}

/// Builds the report that `options` asks for from `dataSource`.
///
/// Throws when the data source fails, such as when git or xccov exits with an error.
public func makeReport(
    options: ReportOptions,
    dataSource: CoverageDataSource
) throws
    -> ReportOutcome
{
    let summary = try dataSource.loadCoverageSummary()
    switch options.changedLinesRequest {
    case .skip:
        return ReportOutcome(
            markdown: renderReport(summary: summary, changedLines: nil),
            warnings: [],
            exitStatus: .success
        )
    case .measure(let baseRef, let minimum):
        let measurement = try measureChangedLines(
            baseRef: baseRef,
            minimum: minimum,
            dataSource: dataSource
        )
        let isBelowMinimum: Bool
        switch evaluateMinimum(of: measurement.report) {
        case .below:
            isBelowMinimum = true
        case .notRequested, .noCountedLines, .meets:
            isBelowMinimum = false
        }
        return ReportOutcome(
            markdown: renderReport(summary: summary, changedLines: measurement.report),
            warnings: measurement.warnings,
            exitStatus: isBelowMinimum ? .belowMinimum : .success
        )
    }
}

/// The changed lines report with the warnings raised while it was measured.
private struct ChangedLinesMeasurement {
    let report: ChangedLinesReport
    let warnings: [String]
}

private func measureChangedLines(
    baseRef: String,
    minimum: MinimumPercent?,
    dataSource: CoverageDataSource
) throws -> ChangedLinesMeasurement {
    let changedFiles = try dataSource.loadChangedFiles(baseRef: baseRef)
    let ignoreList = try dataSource.loadIgnoreList()
    let coveredPaths = try dataSource.listCoveredPaths()
    let countedFiles = changedFiles.filter { !ignoreList.contains(path: $0.path) }
    // A result bundle that another checkout or an older commit built lacks the Swift file.
    // Headers and resources never have coverage, so they are skipped without a warning.
    let warnings = countedFiles.filter {
        !coveredPaths.contains($0.path) && $0.path.hasSuffix(".swift")
    }
    .map { "warning: \($0.path) is not in the result bundle; skipping it" }
    let summaries = try countedFiles.filter { coveredPaths.contains($0.path) }.compactMap { file in
        summarizeChangedLines(
            path: file.path,
            changedLines: file.lines,
            lineCoverage: try dataSource.loadLineCoverage(path: file.path)
        )
    }
    let report = ChangedLinesReport(
        summaries: summaries,
        ignoredPaths: changedFiles.map(\.path).filter(ignoreList.contains(path:)),
        minimum: minimum
    )
    return ChangedLinesMeasurement(report: report, warnings: warnings)
}
