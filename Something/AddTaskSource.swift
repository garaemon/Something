import Foundation

/// Lists an "Add task" row for any non-empty query, without narrowing, and
/// captures the query as a task on pick. A date in the query, such as
/// `tomorrow 9am` or `明日9時`, becomes the schedule of the task, and the row
/// shows how it was read.
struct AddTaskSource: CandidateSource {
    static let addTaskSourceID = CandidateSourceID("addTask")
    let sourceID = AddTaskSource.addTaskSourceID
    /// Returns the current time. Tests inject a fixed one.
    var now: () -> Date = Date.init
    var calendar = Calendar.current
    let captureTask: (TaskDraft) -> Void

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        let title = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return [] }
        let currentDate = now()
        let draft = TaskDateParser.parse(title, now: currentDate, calendar: calendar)
        let candidate = LauncherCandidate(
            id: LauncherCandidateID(sourceID: sourceID, item: title),
            name: makeRowName(of: draft, now: currentDate),
            icon: .systemSymbol("plus.circle"),
            kind: .task,
            actions: makeActions(for: draft, wholeTitle: title)
        )
        return [candidate]
    }

    private func makeRowName(of draft: TaskDraft, now: Date) -> String {
        guard let schedule = draft.schedule else { return "Add task: \(draft.title)" }
        return "Add task: \(draft.title) (\(schedule.makeLabel(now: now, calendar: calendar)))"
    }

    // The second action is the way out when the parser takes a word of the
    // title for a date.
    private func makeActions(for draft: TaskDraft, wholeTitle: String) -> [LauncherAction] {
        let addAction = LauncherAction(title: "Add Task", perform: { captureTask(draft) })
        guard draft.schedule != nil else { return [addAction] }
        let undatedDraft = TaskDraft(title: wholeTitle, schedule: nil)
        return [
            addAction,
            LauncherAction(title: "Add Without Date", perform: { captureTask(undatedDraft) }),
        ]
    }
}
