import Foundation

/// A command that exited with a nonzero status.
public struct CommandFailure: Error, CustomStringConvertible {
    public let arguments: [String]
    public let status: Int32

    public var description: String {
        "\(arguments.joined(separator: " ")) exited with status \(status)"
    }
}

/// Reads coverage with `xcrun xccov` and changes with `git`, which the unit tests must not run.
public struct XcodeCoverageDataSource: CoverageDataSource {
    /// Only app sources count, so that vendored code such as `ThirdParty/` stays out.
    static let countedSourceDirectory = "Something/"

    let resultBundlePath: String
    let repositoryRoot: URL

    /// Locates the repository that holds the current directory.
    ///
    /// `resultBundlePath` is relative to the current directory.
    public static func make(resultBundlePath: String) throws -> XcodeCoverageDataSource {
        let currentDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let topLevelOutput = try runCommand(
            ["git", "rev-parse", "--show-toplevel"],
            in: currentDirectory
        )
        let topLevelPath = String(decoding: topLevelOutput, as: UTF8.self)
            .trimmingCharacters(in: .newlines)
        return XcodeCoverageDataSource(
            resultBundlePath: URL(fileURLWithPath: resultBundlePath).standardizedFileURL.path,
            repositoryRoot: URL(fileURLWithPath: topLevelPath, isDirectory: true)
        )
    }

    public func loadCoverageSummary() throws -> CoverageSummary {
        try parseCoverageSummary(
            json: runInRepository([
                "xcrun", "xccov", "view", "--report", "--json", resultBundlePath,
            ])
        )
    }

    public func loadChangedFiles(baseRef: String) throws -> [ChangedFile] {
        let mergeBase = String(
            decoding: try runInRepository(["git", "merge-base", baseRef, "HEAD"]),
            as: UTF8.self
        ).trimmingCharacters(in: .newlines)
        let diff = try runInRepository([
            "git", "diff", "--unified=0", "--no-color", "--no-renames", "--diff-filter=AM",
            mergeBase, "--", Self.countedSourceDirectory,
        ])
        return parseChangedFiles(unifiedDiff: String(decoding: diff, as: UTF8.self))
    }

    public func loadIgnoreList() throws -> CoverageIgnoreList {
        let ignoreFile = repositoryRoot.appendingPathComponent(".coverage-ignore")
        guard FileManager.default.fileExists(atPath: ignoreFile.path) else {
            return CoverageIgnoreList(globs: [])
        }
        return CoverageIgnoreList(parsing: try String(contentsOf: ignoreFile, encoding: .utf8))
    }

    public func listCoveredPaths() throws -> Set<String> {
        let output = try runInRepository([
            "xcrun", "xccov", "view", "--archive", "--file-list", resultBundlePath,
        ])
        let rootPrefix = repositoryRoot.path + "/"
        let relativePaths = String(decoding: output, as: UTF8.self)
            .split(separator: "\n")
            .filter { $0.hasPrefix(rootPrefix) }
            .map { String($0.dropFirst(rootPrefix.count)) }
        return Set(relativePaths)
    }

    public func loadLineCoverage(path: String) throws -> [LineCoverage] {
        let absolutePath = repositoryRoot.appendingPathComponent(path).path
        return try parseLineCoverage(
            json: runInRepository([
                "xcrun", "xccov", "view", "--archive", "--json", "--file", absolutePath,
                resultBundlePath,
            ])
        )
    }

    private func runInRepository(_ arguments: [String]) throws -> Data {
        try Self.runCommand(arguments, in: repositoryRoot)
    }

    /// Returns the standard output of `arguments`, found on `PATH`. Standard error passes through.
    private static func runCommand(_ arguments: [String], in directory: URL) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = arguments
        process.currentDirectoryURL = directory
        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        try process.run()
        // Reads before waiting, because a large output fills the pipe and blocks the process.
        let output = outputPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw CommandFailure(arguments: arguments, status: process.terminationStatus)
        }
        return output
    }
}
