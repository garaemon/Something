import Foundation

/// The day of a task, with the time of day when the user gave one.
struct TaskSchedule: Equatable {
    /// The start of the day when `hasTime` is false.
    let date: Date
    let hasTime: Bool

    /// The text that the "Add task" row shows, such as `tomorrow 09:00` or
    /// `Fri, Nov 20`. The year shows only when it differs from the current one.
    func makeLabel(now: Date, calendar: Calendar) -> String {
        let dayText = makeDayText(now: now, calendar: calendar)
        guard hasTime else { return dayText }
        return "\(dayText) \(makeFormatter("HH:mm", calendar: calendar).string(from: date))"
    }

    private func makeDayText(now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
            calendar.isDate(date, inSameDayAs: tomorrow)
        {
            return "tomorrow"
        }
        let isThisYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
        let pattern = isThisYear ? "EEE, MMM d" : "EEE, MMM d, yyyy"
        return makeFormatter(pattern, calendar: calendar).string(from: date)
    }

    private func makeFormatter(_ pattern: String, calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter
    }
}

/// A task that the launcher is about to capture.
struct TaskDraft: Equatable {
    let title: String
    /// When the task is due to start, or nil for a task without a date.
    let schedule: TaskSchedule?
}
