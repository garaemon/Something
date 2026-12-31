import Foundation

/// What the mascot asks in its speech bubble.
struct CheckInQuestion: Equatable {
    let text: String
    /// The date of the task, such as `today 09:00`, or nil without one.
    let detail: String?
    /// The task that the answer changes, or nil when nothing is due.
    let task: OrgTask?

    /// Asks about the open task that came due last, because the user still
    /// remembers it. A task that is scheduled for a day without a time is due
    /// all day.
    static func make(for tasks: [OrgTask], now: Date, calendar: Calendar) -> CheckInQuestion {
        let dueTasks = tasks.filter { task in
            task.isOpen && task.schedule.map { $0.date <= now } == true
        }
        let latestTask = dueTasks.max { lhs, rhs in
            (lhs.schedule?.date ?? .distantPast) < (rhs.schedule?.date ?? .distantPast)
        }
        guard let latestTask else {
            return CheckInQuestion(text: "Nothing is due right now.", detail: nil, task: nil)
        }
        return CheckInQuestion(
            text: "Did you finish “\(latestTask.title)”?",
            detail: latestTask.schedule?.makeLabel(now: now, calendar: calendar),
            task: latestTask
        )
    }
}

/// A button under the question.
struct CheckInButton {
    let title: String
    let perform: () -> Void
}
