import Foundation
import System

/// A command that exited with a nonzero status.
public struct CommandFailure: Error, CustomStringConvertible {
    public let arguments: [String]
    public let status: Int32

    public var description: String {
        "\(arguments.joined(separator: " ")) exited with status \(status)"
    }
}

/// Returns the paths in `xccov view --archive --file-list` output that lie under
/// `repositoryRoot`, relative to it.
public func relativizeCoveredPaths(fileList: String, repositoryRoot: URL) -> Set<RepositoryPath> {
    let rootPath = FilePath(repositoryRoot.path)
    let relativePaths = fileList.split(separator: "\n").compactMap {
        RepositoryPath(relativizing: FilePath(String($0)), from: rootPath)
    }
    return Set(relativePaths)
}

/// The environment variables of the commands that a data source runs.
public enum CommandEnvironment: Sendable {
    case inherited
    case replaced([String: String])
}

/// Reads coverage with `xcrun xccov` and changes with `git`.
public struct XcodeCoverageDataSource: CoverageDataSource {
    /// Only app sources count, so that vendored code such as `ThirdParty/` stays out.
    static let countedSourceDirectory = "Something/"

    let resultBundle: URL
    let repositoryRoot: URL
    let environment: CommandEnvironment

    /// `resultBundle` and `repositoryRoot` are absolute file URLs.
    public init(
        resultBundle: URL,
        repositoryRoot: URL,
        environment: CommandEnvironment = .inherited
    ) {
        self.resultBundle = resultBundle
        self.repositoryRoot = repositoryRoot
        self.environment = environment
    }

    /// Locates the repository that holds the current directory.
    public static func make(resultBundle: URL) throws -> XcodeCoverageDataSource {
        let currentDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let topLevelOutput = try runCommand(
            ["git", "rev-parse", "--show-toplevel"],
            in: currentDirectory,
            environment: .inherited
        )
        let topLevelPath = String(decoding: topLevelOutput, as: UTF8.self)
            .trimmingCharacters(in: .newlines)
        return XcodeCoverageDataSource(
            resultBundle: resultBundle,
            repositoryRoot: URL(fileURLWithPath: topLevelPath, isDirectory: true)
        )
    }

    public func loadCoverageSummary() throws -> CoverageSummary {
        try parseCoverageSummary(
            json: runInRepository([
                "xcrun", "xccov", "view", "--report", "--json", resultBundle.path,
            ])
        )
    }

    public func loadChangedFiles(baseRef: String) throws -> [ChangedFile] {
        let mergeBase = String(
            decoding: try runInRepository(["git", "merge-base", baseRef, "HEAD"]),
            as: UTF8.self
        ).trimmingCharacters(in: .newlines)
        // Pins the `a/` and `b/` prefixes, unquoted paths, separate hunks, and the real line
        // numbers that the parser expects, whatever the user's diff.noprefix,
        // diff.mnemonicPrefix, diff.interHunkContext, diff.external, textconv, and
        // core.quotePath say.
        let diff = try runInRepository([
            "git", "-c", "core.quotePath=false", "diff", "--unified=0", "--inter-hunk-context=0",
            "--no-color", "--no-renames", "--no-ext-diff", "--no-textconv", "--src-prefix=a/",
            "--dst-prefix=b/", "--diff-filter=AM", mergeBase, "--", Self.countedSourceDirectory,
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

    public func listCoveredPaths() throws -> Set<RepositoryPath> {
        let output = try runInRepository([
            "xcrun", "xccov", "view", "--archive", "--file-list", resultBundle.path,
        ])
        return relativizeCoveredPaths(
            fileList: String(decoding: output, as: UTF8.self),
            repositoryRoot: repositoryRoot
        )
    }

    public func loadLineCoverage(path: RepositoryPath) throws -> [LineCoverage] {
        let absolutePath = path.absoluteURL(in: repositoryRoot).path
        return try parseLineCoverage(
            json: runInRepository([
                "xcrun", "xccov", "view", "--archive", "--json", "--file", absolutePath,
                resultBundle.path,
            ])
        )
    }

    private func runInRepository(_ arguments: [String]) throws -> Data {
        try Self.runCommand(arguments, in: repositoryRoot, environment: environment)
    }

    /// Returns the standard output of `arguments`, found on `PATH`. Standard error passes through.
    private static func runCommand(
        _ arguments: [String],
        in directory: URL,
        environment: CommandEnvironment
    ) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = arguments
        process.currentDirectoryURL = directory
        switch environment {
        case .inherited:
            break
        case .replaced(let variables):
            process.environment = variables
        }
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
