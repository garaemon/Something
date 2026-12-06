import Foundation

/// The lines that the working tree adds or changes in one file.
public struct ChangedFile: Equatable, Sendable {
    public let path: RepositoryPath
    /// The 1-based line numbers in the working tree, in ascending order.
    public let lines: [Int]

    public init(path: RepositoryPath, lines: [Int]) {
        self.path = path
        self.lines = lines
    }
}

/// Returns the added and changed lines of each file in the output of `git diff --unified=0`,
/// sorted by path.
///
/// Only the `+` lines count, so that context lines in a hunk do not. A file whose hunks only
/// delete lines has no changed lines and is left out.
public func parseChangedFiles(unifiedDiff: String) -> [ChangedFile] {
    var linesByPath: [RepositoryPath: [Int]] = [:]
    var currentPath: RepositoryPath?
    var hunkBody = HunkBody(nextNewLine: 0, remainingOldLineCount: 0, remainingNewLineCount: 0)
    // Splits the UTF-8 bytes, because a String treats "\r\n" as one Character that a split on
    // "\n" never finds, and a CRLF source line would then swallow the next hunk header.
    let diffLines = unifiedDiff.utf8.split(
        separator: UInt8(ascii: "\n"),
        omittingEmptySubsequences: false
    ).map { Substring(String(decoding: $0, as: UTF8.self)) }
    for diffLine in diffLines {
        if !hunkBody.isFinished {
            if let addedLine = hunkBody.consume(diffLine), let currentPath {
                linesByPath[currentPath, default: []].append(addedLine)
            }
        } else if diffLine.hasPrefix("+++ ") {
            currentPath = parseNewFilePath(diffLine)
        } else if let header = HunkHeader(parsing: diffLine) {
            hunkBody = HunkBody(
                nextNewLine: header.newLineRange.lowerBound,
                remainingOldLineCount: header.oldLineCount,
                remainingNewLineCount: header.newLineRange.count
            )
        }
    }
    return linesByPath.keys.sorted().map { path in
        ChangedFile(path: path, lines: Array(Set(linesByPath[path] ?? [])).sorted())
    }
}

/// Returns the path in `+++ b/<path>` or `+++ "b/<path>"`, or nil for `+++ /dev/null`.
///
/// Git ends the line with a tab when the path holds a space, so the tab is dropped. Git quotes a
/// path that holds `"`, `\`, or a control character, even with core.quotePath off.
private func parseNewFilePath(_ diffLine: Substring) -> RepositoryPath? {
    let pathField = diffLine.dropFirst("+++ ".count)
    let path: String
    if pathField.hasPrefix("\"") {
        guard let unquotedPath = unquoteGitPath(pathField.dropFirst()) else {
            return nil
        }
        path = unquotedPath
    } else {
        path = String(pathField.hasSuffix("\t") ? pathField.dropLast() : pathField)
    }
    guard path.hasPrefix("b/") else {
        return nil
    }
    return RepositoryPath(String(path.dropFirst("b/".count)))
}

/// Returns the path of a C-style quoted string that git writes, from after its opening quote, or
/// nil when the closing quote is missing.
///
/// Each octal escape, such as `\303`, is one byte of the UTF-8 path.
private func unquoteGitPath(_ quotedText: Substring) -> String? {
    let namedEscapes: [UInt8: UInt8] = [
        UInt8(ascii: "a"): 0x07, UInt8(ascii: "b"): 0x08, UInt8(ascii: "f"): 0x0C,
        UInt8(ascii: "n"): 0x0A, UInt8(ascii: "r"): 0x0D, UInt8(ascii: "t"): 0x09,
        UInt8(ascii: "v"): 0x0B,
    ]
    var pathBytes: [UInt8] = []
    var remainingBytes = Array(quotedText.utf8)[...]
    while let byte = remainingBytes.popFirst() {
        switch byte {
        case UInt8(ascii: "\""):
            return String(decoding: pathBytes, as: UTF8.self)
        case UInt8(ascii: "\\"):
            guard let escapedByte = remainingBytes.popFirst() else {
                return nil
            }
            if let namedByte = namedEscapes[escapedByte] {
                pathBytes.append(namedByte)
            } else if (UInt8(ascii: "0")...UInt8(ascii: "7")).contains(escapedByte) {
                let octalDigits = [escapedByte] + remainingBytes.prefix(2)
                remainingBytes = remainingBytes.dropFirst(2)
                pathBytes.append(
                    octalDigits.reduce(UInt8(0)) { value, digit in
                        value &* 8 &+ (digit &- UInt8(ascii: "0"))
                    }
                )
            } else {
                pathBytes.append(escapedByte)
            }
        default:
            pathBytes.append(byte)
        }
    }
    return nil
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
    /// The working-tree line number of the next `+` or context line.
    var nextNewLine: Int
    var remainingOldLineCount: Int
    var remainingNewLineCount: Int

    var isFinished: Bool { remainingOldLineCount <= 0 && remainingNewLineCount <= 0 }

    /// Counts one body line, and returns its line number when the line is added.
    ///
    /// A context line counts on both sides. `\ No newline at end of file` counts on neither.
    mutating func consume(_ diffLine: Substring) -> Int? {
        switch diffLine.first {
        case "-":
            remainingOldLineCount -= 1
            return nil
        case "+":
            remainingNewLineCount -= 1
            nextNewLine += 1
            return nextNewLine - 1
        case " ":
            remainingOldLineCount -= 1
            remainingNewLineCount -= 1
            nextNewLine += 1
            return nil
        default:
            return nil
        }
    }
}
