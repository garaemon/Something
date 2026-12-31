import Foundation

/// Lists the open tasks of the org directory for a non-empty query, narrowed
/// by their titles, and opens the picked one in Emacs. The first word `todo`
/// lists every task, narrowed by the words after it. The other actions of a row
/// change the task.
struct TaskSource: CandidateSource {
    static let taskSourceID = CandidateSourceID("tasks")
    static let keyword = "todo"
    /// The most rows that one query lists, so that the files and the web
    /// searches stay within reach.
    static let candidateLimit = 50

    private struct Entry {
        let key: SearchKey
        let candidate: LauncherCandidate
    }

    let sourceID = TaskSource.taskSourceID
    private let entries: [Entry]

    /// Creates a source of the open tasks among `tasks`. The labels of their
    /// dates, such as `today 09:00`, are relative to `now`. Without a
    /// `changeTask`, a row offers only the open action.
    init(
        tasks: [OrgTask],
        now: Date,
        calendar: Calendar,
        openTask: @escaping (OrgTask) -> Void,
        changeTask: ((OrgTaskChange, OrgTask) -> Void)?
    ) {
        let changes = changeTask == nil ? [] : OrgTaskChange.allCases
        entries = Self.sortByDate(tasks.filter(\.isOpen)).map { task in
            Entry(
                key: SearchKey(task.title),
                candidate: LauncherCandidate(
                    id: LauncherCandidateID(sourceID: Self.taskSourceID, item: task.location),
                    name: Self.makeRowName(of: task, now: now, calendar: calendar),
                    icon: .systemSymbol("circle"),
                    kind: .task,
                    actions: [LauncherAction(title: "Open in Emacs", perform: { openTask(task) })]
                        + changes.map { change in
                            LauncherAction(
                                title: change.actionTitle,
                                perform: { changeTask?(change, task) }
                            )
                        }
                )
            )
        }
    }

    // An empty query lists nothing, so that opening the launcher does not bury
    // the commands under every task.
    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        let keywordText = KeywordQuery.extractText(from: query, keyword: Self.keyword)
        let patterns = SearchKey.patterns(of: keywordText ?? query)
        guard keywordText != nil || !patterns.isEmpty else { return [] }
        return entries.lazy.filter { $0.key.containsAll(patterns) }
            .prefix(Self.candidateLimit)
            .map(\.candidate)
    }

    // The earliest date first puts the overdue tasks and those of today on top.
    // Tasks without a date come last, in the order of their files.
    private static func sortByDate(_ tasks: [OrgTask]) -> [OrgTask] {
        tasks.enumerated()
            .sorted { lhs, rhs in
                let lhsDate = lhs.element.schedule?.date ?? .distantFuture
                let rhsDate = rhs.element.schedule?.date ?? .distantFuture
                return lhsDate == rhsDate ? lhs.offset < rhs.offset : lhsDate < rhsDate
            }
            .map(\.element)
    }

    private static func makeRowName(of task: OrgTask, now: Date, calendar: Calendar) -> String {
        guard let schedule = task.schedule else { return task.title }
        return "\(task.title) (\(schedule.makeLabel(now: now, calendar: calendar)))"
    }
}
