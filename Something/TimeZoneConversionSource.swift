import Foundation

/// Lists the result of a query such as `5pm pst in jst`, and copies the result
/// on pick.
struct TimeZoneConversionSource: CandidateSource {
    let sourceID = CandidateSourceID("timeZoneConversion")
    /// Returns the current time. Tests inject a fixed one.
    let now: () -> Date
    /// The zone of a time without a source zone, such as `5pm in jst`.
    let localTimeZone: TimeZone
    /// Puts the result text on the clipboard. Tests inject a recorder.
    let copyText: (String) -> Void

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        guard
            let result = TimeZoneConversion.convert(
                query,
                now: now(),
                localTimeZone: localTimeZone
            )
        else { return [] }
        let resultText = result.resultText
        let resultCandidate = LauncherCandidate(
            id: LauncherCandidateID(sourceID: sourceID, item: resultText),
            name: "= \(resultText)",
            icon: .systemSymbol("clock"),
            kind: .timeZone,
            actions: [LauncherAction(title: "Copy Result", perform: { copyText(resultText) })]
        )
        return [resultCandidate]
    }
}
