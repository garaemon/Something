import Foundation

// The exchange rates of the currency conversion.
extension AppDelegate {
    /// Keeps `loader` for the launcher, reads its cached rates, and starts a
    /// download, which updates the open launcher when it finishes. Returns the
    /// task of the download, or nil when the cached rates are fresh.
    @discardableResult
    func startExchangeRateLoader(_ loader: ExchangeRateLoader) -> Task<Void, Never>? {
        loader.onRatesLoaded = { [weak self] rates in
            self?.launcherViewModel?.replaceSource(Self.makeCurrencyConversionSource(rates))
        }
        loader.loadCachedRates()
        exchangeRateLoader = loader
        return loader.refresh()
    }

    static func makeCurrencyConversionSource(
        _ rates: ExchangeRateTable?
    ) -> CurrencyConversionSource {
        CurrencyConversionSource(rates: rates, copyText: PasteboardWriter.copyText)
    }
}
