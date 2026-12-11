import Foundation

/// The converted value of a query such as `10 km in miles`.
struct UnitConversionResult: Equatable {
    /// The value formatted like a calculator result.
    let valueText: String
    /// The abbreviation of the target unit, such as `mi`.
    let unitSymbol: String
}

/// Converts queries of the form `<number> <unit> (in|to|as) <unit>`.
///
/// The number may be an arithmetic expression, such as `(2 + 3) * 2`.
enum UnitConversion {
    /// Returns the conversion that `query` asks for, or nil when `query` is
    /// not of that form, names an unknown unit, or mixes dimensions, such as
    /// kilometers and kilograms.
    static func convert(_ query: String) -> UnitConversionResult? {
        ConversionQuery.makeReadings(of: query).lazy.compactMap(convert).first
    }

    private static func convert(_ reading: ConversionQuery) -> UnitConversionResult? {
        guard let value = Calculator.evaluateOperand(reading.amountText),
            let source = PhysicalUnitCatalog.findUnit(named: reading.sourceUnitName),
            let target = PhysicalUnitCatalog.findUnit(named: reading.targetUnitName),
            source.category == target.category
        else { return nil }
        let convertedValue = Measurement(value: value, unit: source.unit)
            .converted(to: target.unit).value
        guard convertedValue.isFinite else { return nil }
        return UnitConversionResult(
            valueText: Calculator.formatResult(convertedValue),
            unitSymbol: target.symbol
        )
    }
}
