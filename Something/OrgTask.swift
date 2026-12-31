import Foundation

/// The place of a heading when its file was read. The line is off once the file
/// changes above it.
struct OrgTaskLocation: Hashable {
    let fileURL: URL
    /// 1 for the first line, as editors count.
    let lineNumber: Int
}

/// A heading of an Org file with a TODO keyword.
struct OrgTask: Equatable {
    /// The text of the heading without the keyword, the priority, and the tags.
    let title: String
    /// The keyword, such as `TODO` or `DONE`.
    let keyword: String
    /// Whether the keyword is one of those that wait for work, not one that
    /// ends a task.
    let isOpen: Bool
    /// The `SCHEDULED` date, or nil for a task without one.
    let schedule: TaskSchedule?
    let location: OrgTaskLocation
    /// The whole line of the heading, by which Emacs recognizes it.
    let headingLine: String
}
