import Foundation

/// The globs of `.coverage-ignore`: the sources whose changed lines do not count.
public struct CoverageIgnoreList: Equatable, Sendable {
    public let globs: [String]

    public init(globs: [String]) {
        self.globs = globs
    }

    /// Reads one glob per line, skipping empty lines and lines that start with `#`.
    ///
    /// Whitespace around a glob is dropped, so that CRLF line endings and trailing spaces do not
    /// keep it from matching.
    public init(parsing text: String) {
        self.globs = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    /// Returns whether a glob matches `path`.
    ///
    /// A `*` also matches `/`, as in a Bash `[[ == ]]` pattern.
    public func contains(path: RepositoryPath) -> Bool {
        // Without FNM_PATHNAME, fnmatch lets `*` match `/`.
        globs.contains { fnmatch($0, path.description, 0) == 0 }
    }
}
