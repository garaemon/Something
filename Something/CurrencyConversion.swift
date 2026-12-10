import Foundation

/// The converted amount of a query such as `100 usd in jpy`.
struct CurrencyConversionResult: Equatable {
    /// The amount with the minor units of the target currency, such as `1.50`
    /// for dollars and `175` for yen, without grouping separators.
    let amountText: String
    let currency: CurrencyCode
    /// The day of the rates that the conversion used.
    let rateDate: ExchangeRateDate
}

/// Converts queries of the form `<amount> <currency> (in|to|as) <currency>`
/// with the rates of an `ExchangeRateTable`.
enum CurrencyConversion {
    // Only names that no physical unit uses: `pound` stays a unit of mass.
    private static let currencyCodesByName: [String: String] = [
        "dollar": "USD", "dollars": "USD",
        "euro": "EUR", "euros": "EUR",
        "yen": "JPY",
        "yuan": "CNY",
        "won": "KRW",
        "franc": "CHF", "francs": "CHF",
        "rupee": "INR", "rupees": "INR",
    ]

    /// Returns the conversion that `query` asks for, or nil when `query` is
    /// not of that form or names a currency that `rates` lacks.
    static func convert(_ query: String, rates: ExchangeRateTable) -> CurrencyConversionResult? {
        ConversionQuery.makeReadings(of: query).lazy
            .compactMap { convert($0, rates: rates) }
            .first
    }

    /// Returns the currency that `name` stands for: an ISO code in any case,
    /// or a name such as `dollars` or `yen`.
    static func findCurrency(named name: String) -> CurrencyCode? {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return CurrencyCode(parsing: currencyCodesByName[normalizedName] ?? normalizedName)
    }

    private static func convert(
        _ reading: ConversionQuery,
        rates: ExchangeRateTable
    ) -> CurrencyConversionResult? {
        guard let amount = Calculator.evaluateOperand(reading.amountText),
            let source = findCurrency(named: reading.sourceUnitName),
            let target = findCurrency(named: reading.targetUnitName),
            let convertedAmount = rates.convert(amount, from: source, to: target),
            convertedAmount.isFinite
        else { return nil }
        return CurrencyConversionResult(
            amountText: formatAmount(convertedAmount, in: target),
            currency: target,
            rateDate: rates.date
        )
    }

    // ICU knows the minor units of each currency, such as 2 for USD and 0 for
    // JPY. The POSIX locale keeps `.` as the decimal mark and drops grouping,
    // so that the copied amount pastes into a calculator or a spreadsheet.
    private static func formatAmount(_ amount: Double, in currency: CurrencyCode) -> String {
        let currencyFormatter = NumberFormatter()
        currencyFormatter.numberStyle = .currency
        currencyFormatter.currencyCode = currency.rawValue
        let amountFormatter = NumberFormatter()
        amountFormatter.locale = Locale(identifier: "en_US_POSIX")
        amountFormatter.numberStyle = .decimal
        amountFormatter.usesGroupingSeparator = false
        amountFormatter.minimumFractionDigits = currencyFormatter.maximumFractionDigits
        amountFormatter.maximumFractionDigits = currencyFormatter.maximumFractionDigits
        return amountFormatter.string(from: NSNumber(value: amount)) ?? String(amount)
    }
}
