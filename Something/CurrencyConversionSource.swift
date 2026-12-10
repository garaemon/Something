import Foundation

/// Lists the result of a query such as `100 usd in jpy` with the day of the
/// rate, and copies the result on pick.
struct CurrencyConversionSource: CandidateSource {
    let sourceID = CandidateSourceID("currencyConversion")
    /// The rates to convert with, or nil before the first load, which lists nothing.
    let rates: ExchangeRateTable?
    /// Puts the result text on the clipboard. Tests inject a recorder.
    let copyText: (String) -> Void

    func makeCandidates(matching query: String) -> [LauncherCandidate] {
        guard let rates, let result = CurrencyConversion.convert(query, rates: rates) else {
            return []
        }
        let resultText = "\(result.amountText) \(result.currency.rawValue)"
        let resultCandidate = LauncherCandidate(
            id: LauncherCandidateID(sourceID: sourceID, item: resultText),
            name: "= \(resultText) (rate of \(result.rateDate.text))",
            icon: .systemSymbol("banknote"),
            kind: .currency,
            actions: [LauncherAction(title: "Copy Result", perform: { copyText(resultText) })]
        )
        return [resultCandidate]
    }
}
