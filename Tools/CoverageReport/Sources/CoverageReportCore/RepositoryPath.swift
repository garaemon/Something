import Foundation
import System

/// A path relative to the repository root, such as `Something/AppDelegate.swift`.
///
/// Git and the report name files this way, while xccov names them by absolute path. The type
/// keeps the two apart, so that an absolute path never reaches a place that expects a relative
/// one.
public struct RepositoryPath: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let filePath: FilePath

    /// Returns nil for an empty or absolute path.
    public init?(_ text: String) {
        let filePath = FilePath(text)
        guard !filePath.isEmpty, filePath.isRelative else {
            return nil
        }
        self.filePath = filePath
    }

    /// Returns the part of `absolutePath` under `repositoryRoot`, or nil when the path lies
    /// outside of it.
    public init?(relativizing absolutePath: FilePath, from repositoryRoot: FilePath) {
        // removePrefix compares whole components, so `/repo` is no prefix of `/repository`.
        var relativePath = absolutePath.lexicallyNormalized()
        guard relativePath.removePrefix(repositoryRoot.lexicallyNormalized()),
            !relativePath.isEmpty
        else {
            return nil
        }
        self.filePath = relativePath
    }

    public var description: String { filePath.string }

    /// Returns whether the file name ends with `.<fileExtension>`, such as `swift`.
    public func hasExtension(_ fileExtension: String) -> Bool {
        filePath.extension == fileExtension
    }

    /// Returns the absolute URL of the path inside `repositoryRoot`.
    public func absoluteURL(in repositoryRoot: URL) -> URL {
        repositoryRoot.appendingPathComponent(filePath.string)
    }

    /// Orders paths by their text, so that reports list files in the same order on every machine.
    public static func < (left: RepositoryPath, right: RepositoryPath) -> Bool {
        left.filePath.string < right.filePath.string
    }
}
