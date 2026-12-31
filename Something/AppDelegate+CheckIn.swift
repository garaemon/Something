import AppKit

// The questions of the mascot about the Org tasks.
extension AppDelegate {
    /// Asks about the task that came due last, among those of the last scan.
    func startCheckIn() {
        let scan = taskReminderMonitor?.lastScan ?? .empty
        let question = CheckInQuestion.make(for: scan.tasks, now: Date(), calendar: .current)
        checkInPresenter.show(
            question,
            buttons: makeCheckInButtons(for: question, scan: scan),
            model: settings.mascotModel,
            within: NSScreen.main?.visibleFrame ?? .zero
        )
    }

    /// The answers to `question`. Only Emacs changes a task, so without its
    /// server the only button opens the task.
    func makeCheckInButtons(for question: CheckInQuestion, scan: OrgTaskScan) -> [CheckInButton] {
        guard let task = question.task else { return [] }
        guard scan.isEmacsServerRunning else {
            let openButton = CheckInButton(
                title: "Open in Emacs",
                perform: { OrgTaskOpener.openTask(at: task.location) }
            )
            return [openButton]
        }
        let answers: [(title: String, change: OrgTaskChange)] = [
            ("Done", .markDone),
            ("Tomorrow", .moveToTomorrow),
            ("Not Doing", .cancel),
        ]
        return answers.map { answer in
            CheckInButton(
                title: answer.title,
                perform: { [weak self] in self?.changeTask(answer.change, task) }
            )
        }
    }
}
