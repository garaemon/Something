import Foundation

/// The line coverage of one source file in `xccov view --report --json`.
public struct FileCoverage: Decodable, Equatable, Sendable {
    public let name: String
    /// The covered share of the executable lines, from 0 to 1.
    public let lineCoverage: Double
    public let coveredLines: Int
    public let executableLines: Int

    public init(name: String, lineCoverage: Double, coveredLines: Int, executableLines: Int) {
        self.name = name
        self.lineCoverage = lineCoverage
        self.coveredLines = coveredLines
        self.executableLines = executableLines
    }
}

/// The line coverage of one target, such as the app, in `xccov view --report --json`.
public struct TargetCoverage: Decodable, Equatable, Sendable {
    public let name: String
    /// The covered share of the executable lines, from 0 to 1.
    public let lineCoverage: Double
    public let coveredLines: Int
    public let executableLines: Int
    public let files: [FileCoverage]

    public init(
        name: String,
        lineCoverage: Double,
        coveredLines: Int,
        executableLines: Int,
        files: [FileCoverage]
    ) {
        self.name = name
        self.lineCoverage = lineCoverage
        self.coveredLines = coveredLines
        self.executableLines = executableLines
        self.files = files
    }
}

/// The whole of `xccov view --report --json`.
public struct CoverageSummary: Decodable, Equatable, Sendable {
    public let targets: [TargetCoverage]

    public init(targets: [TargetCoverage]) {
        self.targets = targets
    }
}

/// One source line in `xccov view --archive --json --file`.
public struct LineCoverage: Decodable, Equatable, Sendable {
    /// The 1-based line number.
    public let line: Int
    public let isExecutable: Bool
    /// The number of runs, which xccov leaves out for a line that is not executable.
    public let executionCount: Int?

    public init(line: Int, isExecutable: Bool, executionCount: Int?) {
        self.line = line
        self.isExecutable = isExecutable
        self.executionCount = executionCount
    }
}

/// Parses `xccov view --report --json`.
public func parseCoverageSummary(json: Data) throws -> CoverageSummary {
    try JSONDecoder().decode(CoverageSummary.self, from: json)
}

/// Parses `xccov view --archive --json --file`, which maps each file path to its lines, and
/// returns the lines of every file in it.
public func parseLineCoverage(json: Data) throws -> [LineCoverage] {
    try JSONDecoder().decode([String: [LineCoverage]].self, from: json)
        .sorted { $0.key < $1.key }
        .flatMap(\.value)
}
