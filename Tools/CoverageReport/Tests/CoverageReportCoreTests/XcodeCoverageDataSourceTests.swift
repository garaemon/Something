import CoverageReportCore
import Foundation
import Testing

private struct GitCommandFailure: Error {
    let arguments: [String]
}

/// The environment of this process without the `GIT_` variables, such as `GIT_DIR` and
/// `GIT_INDEX_FILE` that a Git hook sets, which would point git at the real repository.
private let isolatedGitEnvironment = ProcessInfo.processInfo.environment.filter { name, _ in
    !name.hasPrefix("GIT_")
}

/// A throwaway Git repository with one committed file under `Something/`.
private struct TemporaryRepository {
    let root: URL

    init() throws {
        self.root = FileManager.default.temporaryDirectory
            .appendingPathComponent("coverage-report-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Something"),
            withIntermediateDirectories: true
        )
        try runGit(["init", "--quiet"])
        try runGit(["config", "user.name", "Test"])
        try runGit(["config", "user.email", "test@example.com"])
        try runGit(["config", "commit.gpgsign", "false"])
    }

    func writeFile(_ relativePath: String, _ text: String) throws {
        try text.write(
            to: root.appendingPathComponent(relativePath),
            atomically: true,
            encoding: .utf8
        )
    }

    func commitAll() throws {
        try runGit(["add", "--all"])
        try runGit(["commit", "--quiet", "--message", "Commit"])
    }

    func runGit(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        // Skips the hooks of the user's global configuration, which could fail the commit.
        process.arguments = ["git", "-c", "core.hooksPath=/dev/null"] + arguments
        process.currentDirectoryURL = root
        process.environment = isolatedGitEnvironment
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw GitCommandFailure(arguments: arguments)
        }
    }

    func makeDataSource(
        environment: CommandEnvironment = .replaced(isolatedGitEnvironment)
    ) -> XcodeCoverageDataSource {
        XcodeCoverageDataSource(
            resultBundle: URL(fileURLWithPath: "/unused.xcresult"),
            repositoryRoot: root,
            environment: environment
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

/// Commits `path` with one line, then appends two lines to it in the working tree.
private func makeRepositoryWithEdit(of path: String) throws -> TemporaryRepository {
    let repository = try TemporaryRepository()
    try repository.writeFile(path, "first\n")
    try repository.commitAll()
    try repository.writeFile(path, "first\nsecond\nthird\n")
    return repository
}

@Test func should_list_lines_changed_in_working_tree() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/A.swift")
    defer { repository.remove() }

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2, 3])]
    )
}

@Test func should_list_lines_after_file_without_final_newline() throws {
    let repository = try TemporaryRepository()
    defer { repository.remove() }
    try repository.writeFile("Something/A.swift", "first")
    try repository.commitAll()
    try repository.writeFile("Something/A.swift", "first\nsecond\n")

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [1, 2])]
    )
}

@Test func should_leave_out_changes_outside_counted_directory() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/A.swift")
    defer { repository.remove() }
    try repository.writeFile("Other.swift", "other\n")
    try repository.runGit(["add", "Other.swift"])

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(changedFiles.map(\.path.description) == ["Something/A.swift"])
}

@Test func should_list_changed_lines_when_diff_prefixes_are_turned_off() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/A.swift")
    defer { repository.remove() }
    try repository.runGit(["config", "diff.noprefix", "true"])

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2, 3])]
    )
}

@Test func should_list_changed_lines_when_mnemonic_prefixes_are_on() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/A.swift")
    defer { repository.remove() }
    try repository.runGit(["config", "diff.mnemonicPrefix", "true"])

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2, 3])]
    )
}

@Test func should_list_only_changed_lines_when_hunks_are_merged() throws {
    let repository = try TemporaryRepository()
    defer { repository.remove() }
    try repository.writeFile("Something/A.swift", "a\nb\nc\nd\ne\nf\n")
    try repository.commitAll()
    try repository.writeFile("Something/A.swift", "a\nB\nc\nd\ne\nF\n")
    try repository.runGit(["config", "diff.interHunkContext", "10"])

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2, 6])]
    )
}

@Test func should_list_changed_lines_when_external_diff_is_set() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/A.swift")
    defer { repository.remove() }
    try repository.runGit(["config", "diff.external", "true"])

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2, 3])]
    )
}

@Test func should_list_changed_lines_when_textconv_is_set() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/A.swift")
    defer { repository.remove() }
    try repository.writeFile(".gitattributes", "*.swift diff=blank\n")
    try repository.runGit(["config", "diff.blank.textconv", "true"])

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2, 3])]
    )
}

@Test func should_list_changed_lines_of_path_with_space() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/My File.swift")
    defer { repository.remove() }

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(
        changedFiles == [
            ChangedFile(path: repositoryPath("Something/My File.swift"), lines: [2, 3])
        ]
    )
}

@Test func should_list_changed_lines_of_path_with_non_ascii_name() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/Caf\u{E9}.swift")
    defer { repository.remove() }

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(changedFiles.map(\.path.description) == ["Something/Caf\u{E9}.swift"])
}

@Test func should_list_changed_lines_of_path_with_quote() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/Say \"Hi\".swift")
    defer { repository.remove() }

    let changedFiles = try repository.makeDataSource().loadChangedFiles(baseRef: "HEAD")

    #expect(
        changedFiles == [
            ChangedFile(path: repositoryPath("Something/Say \"Hi\".swift"), lines: [2, 3])
        ]
    )
}

@Test func should_throw_for_unknown_base_ref() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/A.swift")
    defer { repository.remove() }

    #expect(throws: CommandFailure.self) {
        try repository.makeDataSource().loadChangedFiles(baseRef: "no-such-ref")
    }
}

@Test func should_run_git_with_given_environment() throws {
    let repository = try makeRepositoryWithEdit(of: "Something/A.swift")
    defer { repository.remove() }
    let missingGitDirectory = repository.root.appendingPathComponent("missing").path
    let dataSource = repository.makeDataSource(
        environment: .replaced(
            isolatedGitEnvironment.merging(["GIT_DIR": missingGitDirectory]) { $1 }
        )
    )

    #expect(throws: CommandFailure.self) {
        try dataSource.loadChangedFiles(baseRef: "HEAD")
    }
}

@Test func should_read_no_globs_without_ignore_file() throws {
    let repository = try TemporaryRepository()
    defer { repository.remove() }

    let ignoreList = try repository.makeDataSource().loadIgnoreList()

    #expect(ignoreList.globs.isEmpty)
}

@Test func should_read_globs_of_ignore_file() throws {
    let repository = try TemporaryRepository()
    defer { repository.remove() }
    try repository.writeFile(".coverage-ignore", "# Comment.\nSomething/*+Live.swift\n")

    let ignoreList = try repository.makeDataSource().loadIgnoreList()

    #expect(ignoreList.globs == ["Something/*+Live.swift"])
}

@Test func should_make_covered_paths_relative_to_repository_root() {
    let fileList = """
        /repo/Something/A.swift
        /repo/Something/Sub/B.swift
        /elsewhere/Something/C.swift
        /repository/Something/D.swift
        """

    let paths = relativizeCoveredPaths(
        fileList: fileList,
        repositoryRoot: URL(fileURLWithPath: "/repo", isDirectory: true)
    )

    #expect(
        paths == [repositoryPath("Something/A.swift"), repositoryPath("Something/Sub/B.swift")]
    )
}
