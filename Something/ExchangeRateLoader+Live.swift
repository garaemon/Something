import Foundation

// The Frankfurter API serves the reference rates of the European Central Bank
// without an API key. Tests must not run this file, because it downloads.
extension ExchangeRateLoader {
    private static let latestRatesURL = URL(string: "https://api.frankfurter.dev/v1/latest")
    // A stalled request would block every later refresh until it ends, because
    // the loader runs one download at a time.
    private static let requestTimeout: TimeInterval = 10

    /// Returns a loader that caches the rates in the Application Support folder
    /// and downloads them from the Frankfurter API.
    static func makeDefault() -> ExchangeRateLoader {
        ExchangeRateLoader(cacheFile: .makeDefault(), fetchRates: fetchLatestRates)
    }

    @Sendable
    private static func fetchLatestRates() async throws -> Data {
        guard let latestRatesURL else { throw URLError(.badURL) }
        let request = URLRequest(url: latestRatesURL, timeoutInterval: requestTimeout)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
            (200..<300).contains(httpResponse.statusCode)
        else { throw URLError(.badServerResponse) }
        return data
    }
}
