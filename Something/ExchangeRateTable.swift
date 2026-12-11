import Foundation

/// An ISO 4217 currency code, such as `USD`, always three uppercase letters.
struct CurrencyCode: Hashable {
    let rawValue: String

    /// Returns the code that `text` spells in any case, or nil when `text` is
    /// not three ASCII letters.
    init?(parsing text: String) {
        guard text.count == 3, text.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        rawValue = text.uppercased()
    }
}

/// The day that an exchange rate table holds the rates of, as `YYYY-MM-DD`.
struct ExchangeRateDate: Equatable {
    let text: String

    /// Returns the date that `text` spells as `YYYY-MM-DD`, or nil otherwise.
    init?(parsing text: String) {
        guard text.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil else { return nil }
        self.text = text
    }
}

/// Why the response of the exchange rate server could not be read.
enum ExchangeRateParseError: Error, Equatable {
    /// The response is not the JSON object of the server.
    case malformedResponse
    case invalidCurrencyCode(String)
    case invalidDate(String)
    /// A rate is zero, negative, or not finite. Holds the currency code.
    case invalidRate(String)
}

/// The exchange rates of one day against one base currency.
struct ExchangeRateTable: Equatable {
    let base: CurrencyCode
    let date: ExchangeRateDate
    /// How many units of each currency one unit of `base` buys. Holds `base`
    /// itself at 1.
    let unitsPerBase: [CurrencyCode: Double]

    private struct FrankfurterResponse: Decodable {
        let base: String
        let date: String
        let rates: [String: Double]
    }

    /// Returns `amount` of `source` in `target`, or nil when the table lacks
    /// either currency.
    func convert(_ amount: Double, from source: CurrencyCode, to target: CurrencyCode) -> Double? {
        guard let sourceUnitsPerBase = unitsPerBase[source],
            let targetUnitsPerBase = unitsPerBase[target]
        else { return nil }
        return amount / sourceUnitsPerBase * targetUnitsPerBase
    }

    /// Reads the latest rates in the format of the Frankfurter API, such as
    /// `{"base":"EUR","date":"2026-12-09","rates":{"USD":1.088}}`.
    static func parseFrankfurterResponse(_ data: Data) throws -> ExchangeRateTable {
        guard let response = try? JSONDecoder().decode(FrankfurterResponse.self, from: data) else {
            throw ExchangeRateParseError.malformedResponse
        }
        let base = try parseCurrencyCode(response.base)
        guard let date = ExchangeRateDate(parsing: response.date) else {
            throw ExchangeRateParseError.invalidDate(response.date)
        }
        var unitsPerBase = [base: 1.0]
        for (codeText, rate) in response.rates {
            guard rate.isFinite, rate > 0 else {
                throw ExchangeRateParseError.invalidRate(codeText)
            }
            unitsPerBase[try parseCurrencyCode(codeText)] = rate
        }
        return ExchangeRateTable(base: base, date: date, unitsPerBase: unitsPerBase)
    }

    private static func parseCurrencyCode(_ text: String) throws -> CurrencyCode {
        guard let code = CurrencyCode(parsing: text) else {
            throw ExchangeRateParseError.invalidCurrencyCode(text)
        }
        return code
    }
}
