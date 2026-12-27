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
}
