import Foundation

/// Reads and writes the text files of the org directory.
struct OrgFileSystem {
    /// Returns the text of the file, or nil when the file does not exist.
    /// Throws when the file exists but cannot be read, so that a capture
    /// never overwrites a note it could not read.
    let readText: (URL) throws -> String?
    /// Replaces the file with the text, creating missing folders.
    let writeText: (String, URL) throws -> Void
}

/// The text of Org entries and the path of the daily note. Pure, so that tests
/// pin every character.
struct OrgTaskFormat {
    let calendar: Calendar

    /// The Org tag on every captured heading, so that an agenda search such as
    /// `+something` finds the tasks that came from the launcher.
    static let captureTag = "something"

    /// The top-level heading of a captured task, in the shape of the other
    /// entries of a daily note. The title is one line. A schedule adds the
    /// `SCHEDULED` line, which Org expects right under the heading.
    func makeEntry(title: String, schedule: TaskSchedule? = nil, at date: Date) -> String {
        let oneLineTitle = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let createdTimestamp = format(date, pattern: "yyyy-MM-dd EEE HH:mm")
        return "* TODO \(oneLineTitle) :\(Self.captureTag):\n"
            + (schedule.map(makeScheduledLine) ?? "")
            + ":PROPERTIES:\n:CREATED:  [\(createdTimestamp)]\n:END:\n"
    }

    private func makeScheduledLine(_ schedule: TaskSchedule) -> String {
        let pattern = schedule.hasTime ? "yyyy-MM-dd EEE HH:mm" : "yyyy-MM-dd EEE"
        return "SCHEDULED: <\(format(schedule.date, pattern: pattern))>\n"
    }

    /// `<org directory>/org-roam/daily/YYYY-MM-DD.org` of the day of `date`.
    func makeDailyNoteURL(orgDirectory: URL, at date: Date) -> URL {
        orgDirectory
            .appendingPathComponent("org-roam", isDirectory: true)
            .appendingPathComponent("daily", isDirectory: true)
            .appendingPathComponent("\(format(date, pattern: "yyyy-MM-dd")).org")
    }

    /// The header that org-roam writes into a new daily note: a drawer with a
    /// fresh ID, then the title.
    func makeNewNoteHeader(noteID: String, at date: Date) -> String {
        let title = format(date, pattern: "yyyy-MM-dd")
        return ":PROPERTIES:\n:ID:       \(noteID)\n:END:\n#+title: \(title)\n"
    }

    // The POSIX locale keeps day names in English, as Org writes them, on a
    // Mac whose language is not English.
    private func format(_ date: Date, pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

/// Captures a task into the org-roam daily note of the current day.
///
/// The capturer appends to the file itself instead of going through Emacs, so
/// that a capture works the same whether Emacs runs or not. The trade-offs:
///
/// - An unmodified Emacs buffer of the note shows the heading only with
///   `global-auto-revert-mode` on.
/// - A modified buffer does not revert. Saving it asks for confirmation, and
///   answering yes drops the captured heading.
/// - A new note reaches the org-roam database only on the next
///   `org-roam-db-sync`, because no Emacs save hook runs. Until then,
///   `org-roam-node-find` does not list the note.
struct OrgTaskCapturer {
    let orgDirectory: URL
    let calendar: Calendar
    let now: () -> Date
    let makeNoteID: () -> String
    let fileSystem: OrgFileSystem

    /// Appends `task` as a TODO heading to the daily note of the capture day,
    /// whatever day the task is scheduled for, and creates the note when it is
    /// missing. Returns false for a blank title or an unreadable or unwritable
    /// note.
    func capture(_ task: TaskDraft) -> Bool {
        guard !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        let format = OrgTaskFormat(calendar: calendar)
        let captureDate = now()
        return appendEntry(
            entry: format.makeEntry(
                title: task.title,
                schedule: task.schedule,
                at: captureDate
            ),
            newNoteHeader: format.makeNewNoteHeader(noteID: makeNoteID(), at: captureDate),
            to: format.makeDailyNoteURL(orgDirectory: orgDirectory, at: captureDate)
        )
    }

    private func appendEntry(
        entry: String,
        newNoteHeader: String,
        to noteURL: URL
    ) -> Bool {
        do {
            let existingText = try fileSystem.readText(noteURL)
            let updatedText = Self.makeUpdatedText(
                existingText: existingText,
                entry: entry,
                newNoteHeader: newNoteHeader
            )
            try fileSystem.writeText(updatedText, noteURL)
            return true
        } catch {
            return false
        }
    }

    private static func makeUpdatedText(
        existingText: String?,
        entry: String,
        newNoteHeader: String
    ) -> String {
        guard let existingText, !existingText.isEmpty else { return newNoteHeader + entry }
        let separator = existingText.hasSuffix("\n") ? "" : "\n"
        return existingText + separator + entry
    }
}
