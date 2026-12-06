import Foundation

/// Returns a share from 0 to 1 as a percent with one decimal place, rounded half away from zero,
/// such as `9.0%`, so that a right-aligned column of percentages lines up.
public func formatRoundedPercent(_ share: Double) -> String {
    formatPermille(Int((share * 1000).rounded()))
}

/// Returns `covered / executable` as a percent with one decimal place, truncated, so that 79.98%
/// shows as `79.9%` next to a verdict below 80%.
///
/// `executable` must be positive.
public func formatTruncatedPercent(covered: Int, executable: Int) -> String {
    formatPermille(covered * 1000 / executable)
}

/// Returns the Markdown report: the total of each target, then the changed lines when
/// `changedLines` is given, then a collapsible table of files, least covered first.
public func renderReport(summary: CoverageSummary, changedLines: ChangedLinesReport?) -> String {
    let changedLinesSection = changedLines.map { [""] + renderChangedLines($0) } ?? []
    let lines =
        ["## Unit Test Coverage", ""] + renderTargetTotals(summary) + changedLinesSection + [""]
        + renderFileTable(summary)
    return lines.joined(separator: "\n") + "\n"
}

private func formatPermille(_ permille: Int) -> String {
    "\(permille / 10).\(permille % 10)%"
}

private func renderTargetTotals(_ summary: CoverageSummary) -> [String] {
    summary.targets.map { target in
        "**\(target.name)**: \(formatRoundedPercent(target.lineCoverage))"
            + " (\(target.coveredLines) / \(target.executableLines) lines)"
    }
}

private func renderFileTable(_ summary: CoverageSummary) -> [String] {
    let files = summary.targets.flatMap(\.files).sorted { left, right in
        (left.lineCoverage, left.name) < (right.lineCoverage, right.name)
    }
    let rows = files.map { file in
        "| \(file.name) | \(formatRoundedPercent(file.lineCoverage))"
            + " | \(file.coveredLines) / \(file.executableLines) |"
    }
    return [
        "<details>",
        "<summary>Coverage by file</summary>",
        "",
        "| File | Coverage | Covered lines |",
        "| --- | ---: | ---: |",
    ] + rows + ["", "</details>"]
}

private func renderChangedLines(_ report: ChangedLinesReport) -> [String] {
    renderChangedLinesTotal(report.summaries) + renderUncoveredLines(report.summaries)
        + renderIgnoredPaths(report.ignoredPaths) + renderVerdict(evaluateMinimum(of: report))
}

private func renderChangedLinesTotal(_ summaries: [FileChangeSummary]) -> [String] {
    let total = ChangedLinesTotal(summaries: summaries)
    guard total.executableLineCount > 0 else {
        return ["**Changed lines**: no executable lines changed"]
    }
    let percent = formatTruncatedPercent(
        covered: total.coveredLineCount,
        executable: total.executableLineCount
    )
    return [
        "**Changed lines**: \(percent)"
            + " (\(total.coveredLineCount) / \(total.executableLineCount) lines)"
    ]
}

private func renderUncoveredLines(_ summaries: [FileChangeSummary]) -> [String] {
    let rows = summaries.filter { !$0.uncoveredLines.isEmpty }.map { summary in
        "| \(summary.path) | \(formatLineRanges(summary.uncoveredLines)) |"
    }
    guard !rows.isEmpty else {
        return []
    }
    return [
        "",
        "<details>",
        "<summary>Uncovered changed lines</summary>",
        "",
        "| File | Lines |",
        "| --- | --- |",
    ] + rows + ["", "</details>"]
}

private func renderIgnoredPaths(_ ignoredPaths: [RepositoryPath]) -> [String] {
    guard !ignoredPaths.isEmpty else {
        return []
    }
    let pathList = ignoredPaths.map { "`\($0)`" }.joined(separator: ", ")
    return ["", "Not counted (`.coverage-ignore`): \(pathList)"]
}

private func renderVerdict(_ verdict: MinimumVerdict) -> [String] {
    switch verdict {
    case .notRequested:
        return []
    case .noCountedLines(let minimum):
        return [
            "",
            ":white_check_mark: No counted changed lines to check against the minimum of"
                + " \(minimum.value)%.",
        ]
    case .meets(let minimum):
        return [
            "", ":white_check_mark: Meets the minimum of \(minimum.value)% for the changed lines.",
        ]
    case .below(let minimum):
        return ["", ":x: Below the minimum of \(minimum.value)% for the changed lines."]
    }
}
