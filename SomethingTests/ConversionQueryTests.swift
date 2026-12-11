import XCTest

@testable import Something

final class ConversionQueryTests: XCTestCase {
    func test_should_split_the_amount_and_the_units() {
        let readings = ConversionQuery.makeReadings(of: "10 KM in Miles")

        XCTAssertEqual(
            readings,
            [
                ConversionQuery(
                    sourceText: "10 km",
                    amountText: "10",
                    sourceUnitName: "km",
                    targetUnitName: "miles"
                ),
            ]
        )
    }

    func test_should_list_a_reading_for_each_separator_from_the_left() {
        let readings = ConversionQuery.makeReadings(of: "10 in in cm")

        XCTAssertEqual(readings.map(\.targetUnitName), ["in cm", "cm"])
    }

    func test_should_list_nothing_without_a_separator() {
        XCTAssertTrue(ConversionQuery.makeReadings(of: "10 km miles").isEmpty)
    }
}
