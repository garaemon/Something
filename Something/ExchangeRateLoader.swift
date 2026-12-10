import Foundation
import os

/// Downloads the latest exchange rates as the server's JSON. Tests inject a fake.
typealias ExchangeRateFetcher = @Sendable () async throws -> Data

/// The server's JSON of the last download, and when it was downloaded.
struct ExchangeRateSnapshot: Equatable {
    let data: Data
    let fetchedAt: Date
}

/// Keeps the last download of the rates in one file, so that the launcher
/// converts currencies right after the app starts and while offline.
struct ExchangeRateCacheFile {
    let fileURL: URL

    /// Returns the file at `~/Library/Application Support/Something/exchange-rates.json`.
    static func makeDefault() -> ExchangeRateCacheFile {
        let supportURL = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        return ExchangeRateCacheFile(
            fileURL: supportURL.appendingPathComponent("Something/exchange-rates.json")
        )
    }

    /// Returns the file with its modification date, or nil when it cannot be read.
    func load() -> ExchangeRateSnapshot? {
        guard let data = try? Data(contentsOf: fileURL),
            let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
            let modificationDate = attributes[.modificationDate] as? Date
        else { return nil }
        return ExchangeRateSnapshot(data: data, fetchedAt: modificationDate)
    }

    /// Replaces the file with `data`, creating its folder first.
    func save(_ data: Data) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: .atomic)
    }
}

/// Holds the latest exchange rates and downloads them again once they are old.
@MainActor
final class ExchangeRateLoader {
    /// The age at which the rates download again. The ECB publishes the rates
    /// once per working day, around 16:00 CET.
    static let maximumRateAge: TimeInterval = 6 * 60 * 60
    /// The pause after a failed download, so that every launcher open while
    /// offline does not send a request.
    static let retryInterval: TimeInterval = 10 * 60

    private(set) var rates: ExchangeRateTable?
    /// Receives each newly downloaded table on the main thread.
    var onRatesLoaded: (ExchangeRateTable) -> Void = { _ in }

    private let cacheFile: ExchangeRateCacheFile
    private let fetchRates: ExchangeRateFetcher
    private let now: () -> Date
    private var nextRefreshDate = Date.distantPast
    private var isRefreshing = false
    private static let logger = Logger(subsystem: "com.garaemon.Something", category: "currency")

    init(
        cacheFile: ExchangeRateCacheFile,
        fetchRates: @escaping ExchangeRateFetcher,
        now: @escaping () -> Date = Date.init
    ) {
        self.cacheFile = cacheFile
        self.fetchRates = fetchRates
        self.now = now
    }

    /// Reads the rates of the cache file, if any. A file that fails to parse
    /// is ignored, and the next refresh replaces it.
    func loadCachedRates() {
        guard let snapshot = cacheFile.load(),
            let cachedRates = try? ExchangeRateTable.parseFrankfurterResponse(snapshot.data)
        else { return }
        rates = cachedRates
        nextRefreshDate = snapshot.fetchedAt + Self.maximumRateAge
    }

    /// Starts a download unless the rates are fresh, a download runs, or a
    /// recent download failed. Returns the task of a started download.
    @discardableResult
    func refresh() -> Task<Void, Never>? {
        guard !isRefreshing, now() >= nextRefreshDate else { return nil }
        isRefreshing = true
        return Task { [fetchRates] in
            do {
                finishRefresh(.success(try await fetchRates()))
            } catch {
                finishRefresh(.failure(error))
            }
        }
    }

    private func finishRefresh(_ result: Result<Data, Error>) {
        isRefreshing = false
        do {
            let data = try result.get()
            let downloadedRates = try ExchangeRateTable.parseFrankfurterResponse(data)
            rates = downloadedRates
            nextRefreshDate = now() + Self.maximumRateAge
            saveToCache(data)
            onRatesLoaded(downloadedRates)
        } catch {
            Self.logger.error("Downloading the exchange rates failed: \(error, privacy: .public)")
            nextRefreshDate = now() + Self.retryInterval
        }
    }

    private func saveToCache(_ data: Data) {
        do {
            try cacheFile.save(data)
        } catch {
            Self.logger.error("Saving the exchange rates failed: \(error, privacy: .public)")
        }
    }
}
