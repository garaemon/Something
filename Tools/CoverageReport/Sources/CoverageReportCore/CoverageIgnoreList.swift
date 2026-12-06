import Foundation

/// The globs of `.coverage-ignore`: the sources whose changed lines do not count.
public struct CoverageIgnoreList: Equatable, Sendable {
    public let globs: [String]

    public init(globs: [String]) {
        self.globs = globs
    }

    /// Reads one glob per line, skipping empty lines and lines that start with `#`.
    public init(parsing text: String) {
        self.globs = text.split(separator: "\n")
            .map(String.init)
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    /// Returns whether a glob matches `path`, relative to the repository root.
    ///
    /// A `*` also matches `/`, as in a Bash `[[ == ]]` pattern.
    public func contains(path: String) -> Bool {
        // Without FNM_PATHNAME, fnmatch lets `*` match `/`.
        globs.contains { fnmatch($0, path, 0) == 0 }
    }
}
