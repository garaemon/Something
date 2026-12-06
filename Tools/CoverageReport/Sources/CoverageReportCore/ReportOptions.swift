import Foundation

/// The lowest share of changed lines, in whole percent from 0 to 100, that the tests must cover.
public struct MinimumPercent: Equatable, Sendable {
    public let value: Int

    /// Returns nil unless `text` is an integer from 0 to 100 without a sign or leading zeros.
    public init?(parsing text: String) {
        let hasOnlyDigits = !text.isEmpty && text.allSatisfy(\.isASCIIDigit)
        let hasLeadingZero = text.count > 1 && text.hasPrefix("0")
        guard hasOnlyDigits, !hasLeadingZero, let value = Int(text), value <= 100 else {
            return nil
        }
        self.value = value
    }
}

/// Whether to measure the lines changed since a Git ref, and against which minimum.
///
/// A minimum without a base ref has no lines to check, so the type leaves it out.
public enum ChangedLinesRequest: Equatable, Sendable {
    case skip
    case measure(baseRef: String, minimum: MinimumPercent?)
}

/// The parsed command line of `coverage-report`.
public struct ReportOptions: Equatable, Sendable {
    /// The absolute file URL of the `.xcresult` bundle.
    public let resultBundle: URL
    public let changedLinesRequest: ChangedLinesRequest

    public init(resultBundle: URL, changedLinesRequest: ChangedLinesRequest) {
        self.resultBundle = resultBundle
        self.changedLinesRequest = changedLinesRequest
    }
}

/// A command line that `parseReportOptions(arguments:)` rejects, with the message to print.
public enum UsageError: Error, Equatable, CustomStringConvertible {
    case wrongArgumentCount
    case invalidMinimumPercent(String)
    case minimumWithoutBaseRef

    public var description: String {
        switch self {
        case .wrongArgumentCount:
            return "usage: coverage-report <path to .xcresult> [base ref] [minimum percent]"
        case .invalidMinimumPercent(let text):
            return "error: the minimum percent must be an integer from 0 to 100: \(text)"
        case .minimumWithoutBaseRef:
            return "error: the minimum percent needs a base ref to measure the changed lines"
        }
    }
}

/// Parses `<path to .xcresult> [base ref] [minimum percent]`, without the program name.
///
/// A relative result bundle path resolves against `currentDirectory`. An empty base ref or
/// minimum counts as absent, so that a caller can pass an unset variable.
public func parseReportOptions(
    arguments: [String],
    currentDirectory: URL
) throws(UsageError)
    -> ReportOptions
{
    guard (1...3).contains(arguments.count) else {
        throw .wrongArgumentCount
    }
    let baseRef = arguments.count > 1 ? arguments[1] : ""
    let minimumText = arguments.count > 2 ? arguments[2] : ""
    let minimum = try parseOptionalMinimum(minimumText)
    let request: ChangedLinesRequest
    switch (baseRef.isEmpty, minimum) {
    case (true, nil):
        request = .skip
    case (true, .some):
        throw .minimumWithoutBaseRef
    case (false, _):
        request = .measure(baseRef: baseRef, minimum: minimum)
    }
    let resultBundle = URL(fileURLWithPath: arguments[0], relativeTo: currentDirectory)
        .absoluteURL.standardizedFileURL
    return ReportOptions(resultBundle: resultBundle, changedLinesRequest: request)
}

private func parseOptionalMinimum(_ text: String) throws(UsageError) -> MinimumPercent? {
    guard !text.isEmpty else {
        return nil
    }
    guard let minimum = MinimumPercent(parsing: text) else {
        throw .invalidMinimumPercent(text)
    }
    return minimum
}

extension Character {
    fileprivate var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
