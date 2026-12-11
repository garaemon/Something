import XCTest

@testable import Something

@MainActor
final class ExchangeRateLoaderTests: XCTestCase {
    private let responseData = Data(
        #"{"base":"EUR","date":"2026-12-09","rates":{"USD":1.25}}"#.utf8
    )
    private var temporaryFolder: URL!
    private var cacheFile: ExchangeRateCacheFile!
    private var currentDate = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        temporaryFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        cacheFile = ExchangeRateCacheFile(
            fileURL: temporaryFolder.appendingPathComponent("Something/exchange-rates.json")
        )
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryFolder)
    }

    private func makeLoader(fetchRates: @escaping ExchangeRateFetcher) -> ExchangeRateLoader {
        ExchangeRateLoader(
            cacheFile: cacheFile,
            fetchRates: fetchRates,
            now: { [unowned self] in self.currentDate }
        )
    }

    func test_should_hold_the_downloaded_rates() async {
        let data = responseData
        let loader = makeLoader(fetchRates: { data })

        await loader.refresh()?.value

        XCTAssertEqual(loader.rates?.date.text, "2026-12-09")
    }

    func test_should_report_the_downloaded_rates() async {
        let data = responseData
        let loader = makeLoader(fetchRates: { data })
        var reportedDates: [String] = []
        loader.onRatesLoaded = { reportedDates.append($0.date.text) }

        await loader.refresh()?.value

        XCTAssertEqual(reportedDates, ["2026-12-09"])
    }

    func test_should_save_the_downloaded_rates_to_the_cache_file() async {
        let data = responseData
        let loader = makeLoader(fetchRates: { data })

        await loader.refresh()?.value

        XCTAssertEqual(cacheFile.load()?.data, responseData)
    }

    func test_should_read_the_rates_of_the_cache_file() throws {
        try cacheFile.save(responseData)
        let loader = makeLoader(fetchRates: { throw URLError(.notConnectedToInternet) })

        loader.loadCachedRates()

        XCTAssertEqual(loader.rates?.date.text, "2026-12-09")
    }

    func test_should_not_download_while_the_rates_are_fresh() async {
        let data = responseData
        let loader = makeLoader(fetchRates: { data })
        await loader.refresh()?.value
        currentDate += ExchangeRateLoader.maximumRateAge - 1

        let task = loader.refresh()

        XCTAssertNil(task)
    }

    func test_should_download_again_once_the_rates_are_old() async {
        let data = responseData
        let loader = makeLoader(fetchRates: { data })
        await loader.refresh()?.value
        currentDate += ExchangeRateLoader.maximumRateAge

        let task = loader.refresh()

        XCTAssertNotNil(task)
        await task?.value
    }

    func test_should_not_download_a_fresh_cache_file_again() throws {
        try cacheFile.save(responseData)
        currentDate = Date()
        let loader = makeLoader(fetchRates: { throw URLError(.notConnectedToInternet) })
        loader.loadCachedRates()

        XCTAssertNil(loader.refresh())
    }

    func test_should_not_retry_soon_after_a_failed_download() async {
        let loader = makeLoader(fetchRates: { throw URLError(.notConnectedToInternet) })
        await loader.refresh()?.value
        currentDate += ExchangeRateLoader.retryInterval - 1

        XCTAssertNil(loader.refresh())
    }

    func test_should_retry_once_the_retry_interval_passes() async {
        let loader = makeLoader(fetchRates: { throw URLError(.notConnectedToInternet) })
        await loader.refresh()?.value
        currentDate += ExchangeRateLoader.retryInterval

        let task = loader.refresh()

        XCTAssertNotNil(task)
        await task?.value
    }

    func test_should_keep_the_previous_rates_when_the_response_is_malformed() async throws {
        try cacheFile.save(responseData)
        let loader = makeLoader(fetchRates: { Data("[]".utf8) })
        loader.loadCachedRates()
        currentDate = .distantFuture

        await loader.refresh()?.value

        XCTAssertEqual(loader.rates?.date.text, "2026-12-09")
    }

    func test_should_not_start_a_second_download_while_one_runs() async {
        let gate = AsyncStream<Void>.makeStream()
        let data = responseData
        let loader = makeLoader(fetchRates: {
            for await _ in gate.stream {}
            return data
        })
        let firstTask = loader.refresh()

        let secondTask = loader.refresh()

        XCTAssertNil(secondTask)
        gate.continuation.finish()
        await firstTask?.value
    }

    func test_should_ignore_a_cache_file_that_fails_to_parse() throws {
        try cacheFile.save(Data("not json".utf8))
        let loader = makeLoader(fetchRates: { throw URLError(.notConnectedToInternet) })

        loader.loadCachedRates()

        XCTAssertNil(loader.rates)
    }

    func test_should_download_at_once_over_a_fresh_cache_file_that_fails_to_parse() async throws {
        try cacheFile.save(Data("not json".utf8))
        currentDate = Date()
        let data = responseData
        let loader = makeLoader(fetchRates: { data })
        loader.loadCachedRates()

        let task = loader.refresh()

        XCTAssertNotNil(task)
        await task?.value
    }

    func test_should_load_nothing_from_a_missing_cache_file() {
        XCTAssertNil(cacheFile.load())
    }
}
