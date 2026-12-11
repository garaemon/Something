import XCTest

@testable import Something

final class CurrencyConversionSourceTests: XCTestCase {
    private var rates: ExchangeRateTable {
        get throws {
            try ExchangeRateTable.parseFrankfurterResponse(
                Data(#"{"base":"EUR","date":"2026-12-09","rates":{"JPY":175.0}}"#.utf8)
            )
        }
    }

    func test_should_list_the_converted_amount_with_the_date_of_the_rate() throws {
        let source = CurrencyConversionSource(rates: try rates, copyText: { _ in })

        let names = source.makeCandidates(matching: "2 eur in jpy").map(\.name)

        XCTAssertEqual(names, ["= 350 JPY (rate of 2026-12-09)"])
    }

    func test_should_list_nothing_before_the_rates_load() {
        let source = CurrencyConversionSource(rates: nil, copyText: { _ in })

        XCTAssertTrue(source.makeCandidates(matching: "2 eur in jpy").isEmpty)
    }

    func test_should_tag_the_result_as_currency() throws {
        let source = CurrencyConversionSource(rates: try rates, copyText: { _ in })

        let kinds = source.makeCandidates(matching: "2 eur in jpy").map(\.kind)

        XCTAssertEqual(kinds, [.currency])
    }

    func test_should_copy_the_amount_with_its_currency_on_default_action() throws {
        var copiedTexts: [String] = []
        let source = CurrencyConversionSource(rates: try rates, copyText: { copiedTexts.append($0) })

        source.makeCandidates(matching: "2 eur in jpy").first?.defaultAction?.perform()

        XCTAssertEqual(copiedTexts, ["350 JPY"])
    }
}
