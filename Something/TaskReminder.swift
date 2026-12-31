import Foundation

/// A notification at the scheduled time of a task.
struct TaskReminder: Equatable {
    /// Starts the identifier of every reminder, so that a sync leaves the other
    /// notifications of the app alone.
    static let identifierPrefix = "taskReminder|"

    let title: String
    let date: Date

    /// The same task at the same time has the same identifier on every scan,
    /// and a task that moves to another time gets a new one.
    var id: String {
        "\(Self.identifierPrefix)\(Int(date.timeIntervalSince1970))|\(title)"
    }
}

/// Picks the reminders of the tasks.
enum TaskReminderPlanner {
    /// macOS keeps a limited number of pending notifications per application,
    /// so only the next ones are requested. A later scan requests the rest.
    static let maximumReminderCount = 50

    /// Returns the reminders of the open tasks that are scheduled at a time
    /// after `now`, the next one first. A task with a day but no time has none.
    static func makeReminders(for tasks: [OrgTask], now: Date) -> [TaskReminder] {
        var seenIDs: Set<String> = []
        let reminders = tasks.compactMap { task -> TaskReminder? in
            guard task.isOpen, let schedule = task.schedule, schedule.hasTime, schedule.date > now
            else { return nil }
            return TaskReminder(title: task.title, date: schedule.date)
        }
        .filter { seenIDs.insert($0.id).inserted }
        .sorted { $0.date < $1.date }
        return Array(reminders.prefix(maximumReminderCount))
    }
}
