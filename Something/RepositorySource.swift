import Foundation

/// Lists git repositories, narrowed by their path relative to the repositories
/// folder, and opens the picked one.
struct RepositorySource: CandidateSource {
    let sourceID = CandidateSourceID("repositories")
    // Built once, so that a keystroke neither sorts nor rebuilds the rows.
    private let index: SearchIndex<LauncherCandidate>

    init(repositories: [GhqRepository], openRepository: @escaping (GhqRepository) -> Void) {
        let sourceID = self.sourceID
        let candidates = repositories.map { repository -> LauncherCandidate in
            let openAction = LauncherAction(
                title: "Open in Finder",
                perform: { openRepository(repository) }
            )
            return LauncherCandidate(
                id: LauncherCandidateID(sourceID: sourceID, item: repository),
                name: repository.name,
                icon: .folder,
                kind: .repository,
                actions: [openAction]
            )
        }
        index = SearchIndex(candidates, name: \.name)
    }

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        index.filter(matching: query)
    }
}
