import Foundation

/// The coverage of the changed executable lines of one file.
public struct FileChangeSummary: Equatable, Sendable {
    public let path: RepositoryPath
    public let coveredLineCount: Int
    public let executableLineCount: Int
    /// The changed executable lines that never ran, in ascending order.
    public let uncoveredLines: [Int]

    public init(
        path: RepositoryPath,
        coveredLineCount: Int,
        executableLineCount: Int,
        uncoveredLines: [Int]
    ) {
        self.path = path
        self.coveredLineCount = coveredLineCount
        self.executableLineCount = executableLineCount
        self.uncoveredLines = uncoveredLines
    }
}

/// The coverage of the lines changed since a base ref, before it is rendered.
public struct ChangedLinesReport: Equatable, Sendable {
    /// The counted files that have changed executable lines, sorted by path.
    public let summaries: [FileChangeSummary]
    /// The changed files that `.coverage-ignore` leaves out, sorted by path.
    public let ignoredPaths: [RepositoryPath]
    public let minimum: MinimumPercent?

    public init(
        summaries: [FileChangeSummary],
        ignoredPaths: [RepositoryPath],
        minimum: MinimumPercent?
    ) {
        self.summaries = summaries
        self.ignoredPaths = ignoredPaths
        self.minimum = minimum
    }
}

/// How the changed lines compare with the minimum.
public enum MinimumVerdict: Equatable, Sendable {
    case notRequested
    case noCountedLines(MinimumPercent)
    case meets(MinimumPercent)
    case below(MinimumPercent)
}

/// Returns the coverage of the `changedLines` of the file at `path`, or nil when none of them is
/// executable.
public func summarizeChangedLines(
    path: RepositoryPath,
    changedLines: [Int],
    lineCoverage: [LineCoverage]
) -> FileChangeSummary? {
    let changedLineSet = Set(changedLines)
    let changedExecutableLines = lineCoverage.filter {
        $0.isExecutable && changedLineSet.contains($0.line)
    }
    guard !changedExecutableLines.isEmpty else {
        return nil
    }
    return FileChangeSummary(
        path: path,
        coveredLineCount: changedExecutableLines.filter { ($0.executionCount ?? 0) > 0 }.count,
        executableLineCount: changedExecutableLines.count,
        uncoveredLines: changedExecutableLines.filter { $0.executionCount == 0 }.map(\.line)
    )
}

/// Returns ascending line numbers as ranges, such as `3, 5-7` for `[3, 5, 6, 7]`.
public func formatLineRanges(_ lines: [Int]) -> String {
    let ranges = lines.reduce(into: [ClosedRange<Int>]()) { ranges, line in
        if let lastRange = ranges.last, lastRange.upperBound + 1 == line {
            ranges[ranges.count - 1] = lastRange.lowerBound...line
        } else {
            ranges.append(line...line)
        }
    }
    return ranges.map { range in
        range.lowerBound == range.upperBound
            ? "\(range.lowerBound)" : "\(range.lowerBound)-\(range.upperBound)"
    }.joined(separator: ", ")
}

/// Compares the covered share of all counted changed lines with the minimum of `report`.
public func evaluateMinimum(of report: ChangedLinesReport) -> MinimumVerdict {
    guard let minimum = report.minimum else {
        return .notRequested
    }
    let total = ChangedLinesTotal(summaries: report.summaries)
    guard total.executableLineCount > 0 else {
        return .noCountedLines(minimum)
    }
    // Integer arithmetic, so that exactly 80% meets a minimum of 80 without rounding error.
    let isBelow = total.coveredLineCount * 100 < minimum.value * total.executableLineCount
    return isBelow ? .below(minimum) : .meets(minimum)
}

/// The sum of the changed lines over every counted file.
struct ChangedLinesTotal {
    let coveredLineCount: Int
    let executableLineCount: Int

    init(summaries: [FileChangeSummary]) {
        self.coveredLineCount = summaries.map(\.coveredLineCount).reduce(0, +)
        self.executableLineCount = summaries.map(\.executableLineCount).reduce(0, +)
    }
}
