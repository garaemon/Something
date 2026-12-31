import Foundation

/// Lists one row that makes the mascot ask about a task, when the query matches
/// "Check In".
struct CheckInSource: CandidateSource {
    static let candidateName = "Check In on a Task"
    private static let searchableName = "Check In on a Task Mascot"

    let sourceID = CandidateSourceID("checkIn")
    let startCheckIn: () -> Void

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty,
            !ApplicationMatcher.filterItems([Self.searchableName], matching: query, name: { $0 })
                .isEmpty
        else { return [] }
        let checkInCandidate = LauncherCandidate(
            id: LauncherCandidateID(sourceID: sourceID, item: Self.candidateName),
            name: Self.candidateName,
            icon: .systemSymbol("bubble.left"),
            kind: .task,
            actions: [LauncherAction(title: "Ask Now", perform: startCheckIn)]
        )
        return [checkInCandidate]
    }
}
