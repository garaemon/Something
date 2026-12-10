import XCTest

@testable import Something

final class CurrencyConversionTests: XCTestCase {
    private var rates: ExchangeRateTable {
        get throws {
            try ExchangeRateTable.parseFrankfurterResponse(
                Data(
                    #"{"base":"EUR","date":"2026-12-09","rates":{"JPY":175.0,"USD":1.25}}"#.utf8
                )
            )
        }
    }

    func test_should_convert_dollars_to_yen() throws {
        let result = try XCTUnwrap(CurrencyConversion.convert("100 usd in jpy", rates: rates))

        XCTAssertEqual(result.amountText, "14000")
        XCTAssertEqual(result.currency.rawValue, "JPY")
    }

    func test_should_show_cents_for_dollars() throws {
        let result = try XCTUnwrap(CurrencyConversion.convert("1 eur to usd", rates: rates))

        XCTAssertEqual(result.amountText, "1.25")
    }

    func test_should_show_trailing_zero_cents() throws {
        let result = try XCTUnwrap(CurrencyConversion.convert("1.2 eur to usd", rates: rates))

        XCTAssertEqual(result.amountText, "1.50")
    }

    func test_should_hold_the_date_of_the_rates() throws {
        let result = try XCTUnwrap(CurrencyConversion.convert("1 eur to usd", rates: rates))

        XCTAssertEqual(result.rateDate.text, "2026-12-09")
    }

    func test_should_accept_an_arithmetic_expression_as_the_amount() throws {
        let result = try XCTUnwrap(CurrencyConversion.convert("(1 + 1) * 2 eur in usd", rates: rates))

        XCTAssertEqual(result.amountText, "5.00")
    }

    func test_should_accept_a_currency_name() throws {
        let result = try XCTUnwrap(CurrencyConversion.convert("10 dollars in yen", rates: rates))

        XCTAssertEqual(result.amountText, "1400")
    }

    func test_should_reject_a_currency_that_the_rates_lack() throws {
        XCTAssertNil(CurrencyConversion.convert("10 usd in gbp", rates: try rates))
    }

    func test_should_reject_a_physical_unit() throws {
        XCTAssertNil(CurrencyConversion.convert("10 km in miles", rates: try rates))
    }

    func test_should_reject_a_query_without_an_amount() throws {
        XCTAssertNil(CurrencyConversion.convert("usd in jpy", rates: try rates))
    }

    func test_should_find_a_currency_by_its_symbol_name() {
        XCTAssertEqual(CurrencyConversion.findCurrency(named: "euros")?.rawValue, "EUR")
    }
}
