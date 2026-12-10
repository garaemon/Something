import Foundation

// The exchange rates of the currency conversion.
extension AppDelegate {
    /// Keeps `loader` for the launcher, reads its cached rates, and starts a
    /// download, which updates the open launcher when it finishes.
    func startExchangeRateLoader(_ loader: ExchangeRateLoader) {
        loader.onRatesLoaded = { [weak self] rates in
            self?.launcherViewModel?.replaceSource(Self.makeCurrencyConversionSource(rates))
        }
        loader.loadCachedRates()
        loader.refresh()
        exchangeRateLoader = loader
    }

    static func makeCurrencyConversionSource(
        _ rates: ExchangeRateTable?
    ) -> CurrencyConversionSource {
        CurrencyConversionSource(rates: rates, copyText: PasteboardWriter.copyText)
    }
}
