import XCTest

@testable import Something

final class ExchangeRateTableTests: XCTestCase {
    private let sampleResponse = Data(
        #"{"amount":1.0,"base":"EUR","date":"2026-12-09","rates":{"JPY":175.0,"USD":1.25}}"#.utf8
    )

    func test_should_parse_a_currency_code_in_any_case() {
        XCTAssertEqual(CurrencyCode(parsing: "usd")?.rawValue, "USD")
    }

    func test_should_reject_a_currency_code_that_is_not_three_letters() {
        XCTAssertNil(CurrencyCode(parsing: "us1"))
    }

    func test_should_reject_a_currency_code_of_non_ascii_letters() {
        XCTAssertNil(CurrencyCode(parsing: "\u{00FC}sd"))
    }

    func test_should_parse_a_date() {
        XCTAssertEqual(ExchangeRateDate(parsing: "2026-12-09")?.text, "2026-12-09")
    }

    func test_should_reject_a_date_in_another_format() {
        XCTAssertNil(ExchangeRateDate(parsing: "12/09/2026"))
    }

    func test_should_parse_the_rates_with_the_base_at_one() throws {
        let table = try ExchangeRateTable.parseFrankfurterResponse(sampleResponse)

        XCTAssertEqual(
            table,
            ExchangeRateTable(
                base: try XCTUnwrap(CurrencyCode(parsing: "EUR")),
                date: try XCTUnwrap(ExchangeRateDate(parsing: "2026-12-09")),
                unitsPerBase: [
                    try XCTUnwrap(CurrencyCode(parsing: "EUR")): 1,
                    try XCTUnwrap(CurrencyCode(parsing: "JPY")): 175,
                    try XCTUnwrap(CurrencyCode(parsing: "USD")): 1.25,
                ]
            )
        )
    }

    func test_should_reject_a_response_that_is_not_the_rate_object() {
        XCTAssertThrowsError(try ExchangeRateTable.parseFrankfurterResponse(Data("[]".utf8))) {
            XCTAssertEqual($0 as? ExchangeRateParseError, .malformedResponse)
        }
    }

    func test_should_reject_an_invalid_currency_code() {
        let response = Data(#"{"base":"EUR","date":"2026-12-09","rates":{"X":1.0}}"#.utf8)

        XCTAssertThrowsError(try ExchangeRateTable.parseFrankfurterResponse(response)) {
            XCTAssertEqual($0 as? ExchangeRateParseError, .invalidCurrencyCode("X"))
        }
    }

    func test_should_reject_an_invalid_date() {
        let response = Data(#"{"base":"EUR","date":"today","rates":{"USD":1.0}}"#.utf8)

        XCTAssertThrowsError(try ExchangeRateTable.parseFrankfurterResponse(response)) {
            XCTAssertEqual($0 as? ExchangeRateParseError, .invalidDate("today"))
        }
    }

    func test_should_reject_a_zero_rate() {
        let response = Data(#"{"base":"EUR","date":"2026-12-09","rates":{"USD":0}}"#.utf8)

        XCTAssertThrowsError(try ExchangeRateTable.parseFrankfurterResponse(response)) {
            XCTAssertEqual($0 as? ExchangeRateParseError, .invalidRate("USD"))
        }
    }

    func test_should_convert_between_two_non_base_currencies() throws {
        let table = try ExchangeRateTable.parseFrankfurterResponse(sampleResponse)

        let converted = table.convert(
            10,
            from: try XCTUnwrap(CurrencyCode(parsing: "USD")),
            to: try XCTUnwrap(CurrencyCode(parsing: "JPY"))
        )

        XCTAssertEqual(try XCTUnwrap(converted), 1400, accuracy: 1e-9)
    }

    func test_should_not_convert_a_currency_that_the_table_lacks() throws {
        let table = try ExchangeRateTable.parseFrankfurterResponse(sampleResponse)

        let converted = table.convert(
            10,
            from: try XCTUnwrap(CurrencyCode(parsing: "USD")),
            to: try XCTUnwrap(CurrencyCode(parsing: "GBP"))
        )

        XCTAssertNil(converted)
    }
}
