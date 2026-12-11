import XCTest

@testable import Something

final class TimeZoneCatalogTests: XCTestCase {
    func test_should_find_a_zone_by_its_abbreviation() {
        XCTAssertEqual(TimeZoneCatalog.findTimeZone(named: "jst")?.timeZone.identifier, "Asia/Tokyo")
    }

    func test_should_find_a_zone_by_a_city_of_two_words() {
        XCTAssertEqual(
            TimeZoneCatalog.findTimeZone(named: "new york")?.timeZone.identifier,
            "America/New_York"
        )
    }

    func test_should_read_standard_and_daylight_abbreviations_as_one_zone() {
        XCTAssertEqual(
            TimeZoneCatalog.findTimeZone(named: "pdt"),
            TimeZoneCatalog.findTimeZone(named: "pst")
        )
    }

    func test_should_read_cst_as_us_central_time() {
        XCTAssertEqual(TimeZoneCatalog.findTimeZone(named: "cst")?.timeZone.identifier, "America/Chicago")
    }

    func test_should_find_nothing_for_an_unknown_name() {
        XCTAssertNil(TimeZoneCatalog.findTimeZone(named: "mars"))
    }

    func test_should_build_every_zone() {
        XCTAssertTrue(TimeZoneCatalog.definitions.allSatisfy { $0.zone != nil })
    }
}
