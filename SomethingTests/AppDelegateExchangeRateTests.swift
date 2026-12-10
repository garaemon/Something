import Combine
import XCTest

@testable import Something

@MainActor
final class AppDelegateExchangeRateTests: XCTestCase {
    private let responseData = Data(
        #"{"base":"EUR","date":"2026-12-09","rates":{"JPY":175.0}}"#.utf8
    )

    private func makeAppDelegate() -> AppDelegate {
        let suiteName = "AppDelegateExchangeRateTests.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suiteName) }
        let appDelegate = AppDelegate()
        appDelegate.applicationCatalog = ApplicationCatalog(searchDirectories: [])
        appDelegate.windowCatalog = WindowCatalog(loadWindows: { [] })
        appDelegate.repositoryCatalog = RepositoryCatalog(loadRepositories: { _ in [] })
        appDelegate.fileCatalog = FileCatalog(loadFiles: { _ in [] })
        appDelegate.quicklinkStore = QuicklinkStore(fileURL: URL(fileURLWithPath: "/nonexistent/quicklinks.json"))
        appDelegate.settings = AppSettings(userDefaults: UserDefaults(suiteName: suiteName)!)
        appDelegate.applyActivationPolicy = { _ in }
        addTeardownBlock { @MainActor in appDelegate.window?.close() }
        return appDelegate
    }

    private func makeCacheFile() -> ExchangeRateCacheFile {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return ExchangeRateCacheFile(fileURL: folder.appendingPathComponent("exchange-rates.json"))
    }

    func test_should_show_downloaded_rates_in_open_launcher() throws {
        let appDelegate = makeAppDelegate()
        let gate = AsyncStream<Void>.makeStream()
        let data = responseData
        appDelegate.startExchangeRateLoader(
            ExchangeRateLoader(
                cacheFile: makeCacheFile(),
                fetchRates: {
                    for await _ in gate.stream {}
                    return data
                }
            )
        )
        let conversionDelivered = expectation(description: "the conversion reaches the open launcher")
        conversionDelivered.assertForOverFulfill = false

        appDelegate.openWindow()
        let launcherViewModel = try XCTUnwrap(appDelegate.launcherViewModel)
        launcherViewModel.query = "2 eur in jpy"
        let candidatesSubscription = launcherViewModel.$candidates.sink { candidates in
            if candidates.contains(where: { $0.kind == .currency }) { conversionDelivered.fulfill() }
        }
        gate.continuation.finish()

        wait(for: [conversionDelivered], timeout: 5)
        candidatesSubscription.cancel()
    }

    func test_should_convert_with_cached_rates_at_once() throws {
        let appDelegate = makeAppDelegate()
        let cacheFile = makeCacheFile()
        try cacheFile.save(responseData)
        appDelegate.startExchangeRateLoader(
            ExchangeRateLoader(
                cacheFile: cacheFile,
                fetchRates: { throw URLError(.notConnectedToInternet) }
            )
        )

        appDelegate.openWindow()
        let launcherViewModel = try XCTUnwrap(appDelegate.launcherViewModel)
        launcherViewModel.query = "2 eur in jpy"

        XCTAssertEqual(launcherViewModel.candidates.first?.name, "= 350 JPY (rate of 2026-12-09)")
    }
}
