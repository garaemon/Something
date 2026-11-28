import Foundation

/// Lists application bundles, narrowed by name, and launches the picked one.
struct ApplicationSource: CandidateSource {
    let sourceID = CandidateSourceID("applications")
    // Built once, so that a keystroke neither sorts nor rebuilds the rows.
    private let index: SearchIndex<LauncherCandidate>

    init(
        applications: [LaunchableApplication],
        launchApplication: @escaping (LaunchableApplication) -> Void
    ) {
        let sourceID = self.sourceID
        let candidates = applications.map { application -> LauncherCandidate in
            let openAction = LauncherAction(
                title: "Open",
                perform: { launchApplication(application) }
            )
            return LauncherCandidate(
                id: LauncherCandidateID(sourceID: sourceID, item: application),
                name: application.name,
                icon: .applicationBundle(application),
                kind: .application,
                actions: [openAction]
            )
        }
        index = SearchIndex(candidates, name: \.name)
    }

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        index.filter(matching: query)
    }
}
