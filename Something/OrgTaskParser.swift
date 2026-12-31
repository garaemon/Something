import Foundation

/// The TODO keywords of an Org file.
struct OrgTodoKeywords: Equatable {
    let open: Set<String>
    let done: Set<String>

    /// The keywords of a file without a `#+TODO:` line.
    static let standard = OrgTodoKeywords(
        open: ["TODO", "INPROGRESS"],
        done: ["DONE", "DELEGATED", "CANCELLED"]
    )

    /// Reads the text after `#+TODO:`, such as `TODO(t) WAIT(w@) | DONE(d)`.
    /// Without a bar, the last keyword is the one that ends a task, as in Org.
    init(sequence: Substring) {
        let parts = sequence.split(separator: "|", omittingEmptySubsequences: false)
            .map { part in part.split(whereSeparator: \.isWhitespace).map(Self.stripFastKey) }
        if parts.count > 1 {
            open = Set(parts[0])
            done = Set(parts[1...].joined())
        } else {
            open = Set(parts.joined().dropLast())
            done = Set(parts.joined().suffix(1))
        }
    }

    init(open: Set<String>, done: Set<String>) {
        self.open = open
        self.done = done
    }

    func union(_ other: OrgTodoKeywords) -> OrgTodoKeywords {
        OrgTodoKeywords(open: open.union(other.open), done: done.union(other.done))
    }

    private static func stripFastKey(_ word: Substring) -> String {
        String(word.prefix { $0 != "(" })
    }
}

/// Reads the tasks of an Org file: the headings with a TODO keyword at any
/// depth, and the `SCHEDULED` date on the line under each. Skips everything
/// else.
struct OrgTaskParser {
    /// The calendar of the dates, which Org writes without a time zone.
    let calendar: Calendar

    /// Returns the tasks of the file at `fileURL`, whose text is `text`, in file
    /// order.
    func parse(_ text: String, of fileURL: URL) -> [OrgTask] {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let keywords = Self.readKeywords(lines)
        return lines.indices.compactMap { index in
            guard let heading = Self.parseHeading(lines[index], keywords: keywords) else {
                return nil
            }
            // Org reads the dates only from the line right under the heading.
            let planningLine = index + 1 < lines.count ? lines[index + 1] : ""
            return OrgTask(
                title: heading.title,
                keyword: heading.keyword,
                isOpen: keywords.open.contains(heading.keyword),
                schedule: parseSchedule(planningLine),
                location: OrgTaskLocation(fileURL: fileURL, lineNumber: index + 1),
                headingLine: String(lines[index])
            )
        }
    }

    private static func readKeywords(_ lines: [Substring]) -> OrgTodoKeywords {
        let sequences = lines.compactMap { line -> OrgTodoKeywords? in
            guard line.hasPrefix("#+"), let colon = line.firstIndex(of: ":"),
                ["#+TODO", "#+SEQ_TODO", "#+TYP_TODO"].contains(line[..<colon].uppercased())
            else { return nil }
            return OrgTodoKeywords(sequence: line[line.index(after: colon)...])
        }
        guard let first = sequences.first else { return .standard }
        return sequences.dropFirst().reduce(first) { $0.union($1) }
    }

    private static func parseHeading(
        _ line: Substring,
        keywords: OrgTodoKeywords
    ) -> (keyword: String, title: String)? {
        // Most lines are not headings, and a regular expression on each one
        // would slow down the scan of a large org directory.
        guard line.hasPrefix("*") else { return nil }
        let rest = line.drop { $0 == "*" }
        guard rest.first == " " else { return nil }
        let words = rest.split(maxSplits: 1, whereSeparator: \.isWhitespace)
        guard let keyword = words.first.map(String.init),
            keywords.open.contains(keyword) || keywords.done.contains(keyword)
        else { return nil }
        let title = (words.count > 1 ? String(words[1]) : "")
            .replacingOccurrences(
                of: #"^\s*\[#[A-Za-z0-9]+\]\s*"#,
                with: "",
                options: .regularExpression
            )
            .replacingOccurrences(
                of: #"(^|\s+):[\p{L}\p{N}_@#%:]+:\s*$"#,
                with: "",
                options: .regularExpression
            )
        return (keyword, title.trimmingCharacters(in: .whitespaces))
    }

    // An active timestamp such as `<2026-11-18 Wed 09:00 +1w>`. The day name is
    // in the language of the Emacs that wrote it.
    private static let scheduledPattern =
        #"SCHEDULED:\s*<([0-9]{4})-([0-9]{2})-([0-9]{2})"#
        + #"(?: +[^\s0-9>+.-][^\s>]*)?(?: +([0-9]{1,2}):([0-9]{2}))?[^>]*>"#
    private static let scheduledExpression = try? NSRegularExpression(pattern: scheduledPattern)

    private func parseSchedule(_ line: Substring) -> TaskSchedule? {
        guard line.contains("SCHEDULED:") else { return nil }
        let text = String(line)
        let wholeRange = NSRange(text.startIndex..., in: text)
        guard let match = Self.scheduledExpression?.firstMatch(in: text, range: wholeRange) else {
            return nil
        }
        let numbers = (1...5).map { group in
            Range(match.range(at: group), in: text).flatMap { Int(text[$0]) }
        }
        let components = DateComponents(
            year: numbers[0],
            month: numbers[1],
            day: numbers[2],
            hour: numbers[3] ?? 0,
            minute: numbers[4] ?? 0
        )
        return calendar.date(from: components)
            .map { TaskSchedule(date: $0, hasTime: numbers[3] != nil) }
    }
}
