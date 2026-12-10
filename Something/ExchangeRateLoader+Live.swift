import Foundation

// The Frankfurter API serves the reference rates of the European Central Bank
// without an API key. Tests must not run this file, because it downloads.
extension ExchangeRateLoader {
    private static let latestRatesURL = URL(string: "https://api.frankfurter.dev/v1/latest")

    /// Returns a loader that caches the rates in the Application Support folder
    /// and downloads them from the Frankfurter API.
    static func makeDefault() -> ExchangeRateLoader {
        ExchangeRateLoader(cacheFile: .makeDefault(), fetchRates: fetchLatestRates)
    }

    @Sendable
    private static func fetchLatestRates() async throws -> Data {
        guard let latestRatesURL else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(from: latestRatesURL)
        guard let httpResponse = response as? HTTPURLResponse,
            (200..<300).contains(httpResponse.statusCode)
        else { throw URLError(.badServerResponse) }
        return data
    }
}
