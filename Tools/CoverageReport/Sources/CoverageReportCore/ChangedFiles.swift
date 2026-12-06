import Foundation

/// The lines that the working tree adds or changes in one file.
public struct ChangedFile: Equatable, Sendable {
    /// The path relative to the repository root, such as `Something/AppDelegate.swift`.
    public let path: String
    /// The 1-based line numbers in the working tree, in ascending order.
    public let lines: [Int]

    public init(path: String, lines: [Int]) {
        self.path = path
        self.lines = lines
    }
}

/// Returns the added and changed lines of each file in the output of `git diff --unified=0`,
/// sorted by path.
///
/// A file whose hunks only delete lines has no changed lines and is left out.
public func parseChangedFiles(unifiedDiff: String) -> [ChangedFile] {
    var linesByPath: [String: [Int]] = [:]
    var currentPath: String?
    var hunkBody = HunkBody(remainingOldLineCount: 0, remainingNewLineCount: 0)
    // Splits the UTF-8 bytes, because a String treats "\r\n" as one Character that a split on
    // "\n" never finds, and a CRLF source line would then swallow the next hunk header.
    let diffLines = unifiedDiff.utf8.split(
        separator: UInt8(ascii: "\n"),
        omittingEmptySubsequences: false
    ).map { Substring(String(decoding: $0, as: UTF8.self)) }
    for diffLine in diffLines {
        if !hunkBody.isFinished {
            hunkBody.consume(diffLine)
        } else if diffLine.hasPrefix("+++ ") {
            currentPath = diffLine.hasPrefix("+++ b/") ? String(diffLine.dropFirst(6)) : nil
        } else if let header = HunkHeader(parsing: diffLine) {
            hunkBody = HunkBody(
                remainingOldLineCount: header.oldLineCount,
                remainingNewLineCount: header.newLineRange.count
            )
            if let currentPath, !header.newLineRange.isEmpty {
                linesByPath[currentPath, default: []].append(contentsOf: header.newLineRange)
            }
        }
    }
    return linesByPath.keys.sorted().map { path in
        ChangedFile(path: path, lines: Array(Set(linesByPath[path] ?? [])).sorted())
    }
}

/// The ranges in `@@ -<old start>[,<old count>] +<new start>[,<new count>] @@`, where a missing
/// count means one line.
private struct HunkHeader {
    let oldLineCount: Int
    let newLineRange: Range<Int>

    init?(parsing diffLine: Substring) {
        let fields = diffLine.split(separator: " ")
        guard fields.count >= 4, fields[0] == "@@", fields[1].hasPrefix("-"),
            fields[2].hasPrefix("+"),
            let oldRange = Self.parseRange(fields[1].dropFirst()),
            let newRange = Self.parseRange(fields[2].dropFirst())
        else {
            return nil
        }
        self.oldLineCount = oldRange.count
        self.newLineRange = newRange
    }

    private static func parseRange(_ text: Substring) -> Range<Int>? {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        guard let start = Int(parts[0]) else {
            return nil
        }
        switch parts.count {
        case 1:
            return start..<(start + 1)
        case 2:
            guard let count = Int(parts[1]), count >= 0 else {
                return nil
            }
            return start..<(start + count)
        default:
            return nil
        }
    }
}

/// The lines of a hunk that are still to come, so that a removed or added line that reads like a
/// header is not taken for one.
private struct HunkBody {
    var remainingOldLineCount: Int
    var remainingNewLineCount: Int

    var isFinished: Bool { remainingOldLineCount <= 0 && remainingNewLineCount <= 0 }

    /// Counts one body line. `\ No newline at end of file` counts as neither side.
    mutating func consume(_ diffLine: Substring) {
        switch diffLine.first {
        case "-":
            remainingOldLineCount -= 1
        case "+":
            remainingNewLineCount -= 1
        default:
            break
        }
    }
}
