import Foundation

/// Lists windows of running applications, narrowed by application name and
/// title, and brings the picked one to the front.
struct WindowSource: CandidateSource {
    let sourceID = CandidateSourceID("windows")
    // Built once, so that a keystroke neither sorts nor rebuilds the rows.
    private let index: SearchIndex<LauncherCandidate>

    init(windows: [SwitchableWindow], raiseWindow: @escaping (SwitchableWindow) -> Void) {
        let sourceID = self.sourceID
        let candidates = windows.map { window -> LauncherCandidate in
            let raiseAction = LauncherAction(
                title: "Switch to Window",
                perform: { raiseWindow(window) }
            )
            return LauncherCandidate(
                id: LauncherCandidateID(sourceID: sourceID, item: window),
                name: window.name,
                icon: .runningApplication(window.processIdentifier),
                kind: .window,
                actions: [raiseAction]
            )
        }
        index = SearchIndex(candidates, name: \.name)
    }

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        index.filter(matching: query)
    }
}
