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

    func test_should_find_the_label_of_an_identifier() {
        XCTAssertEqual(TimeZoneCatalog.findLabel(forIdentifier: "Asia/Tokyo"), "JST")
    }

    func test_should_find_the_label_of_an_identifier_by_its_city() {
        XCTAssertEqual(TimeZoneCatalog.findLabel(forIdentifier: "Europe/Paris"), "Central Europe")
    }

    func test_should_label_a_system_zone_outside_the_list_by_its_city() {
        XCTAssertEqual(TimeZoneCatalog.findLabel(forIdentifier: "Asia/Kathmandu"), "Kathmandu")
    }

    func test_should_find_no_label_for_an_unknown_identifier() {
        XCTAssertNil(TimeZoneCatalog.findLabel(forIdentifier: "Mars/Olympus_Mons"))
    }

    func test_should_find_any_system_zone_by_its_city() {
        let zone = TimeZoneCatalog.findTimeZone(named: "sao paulo")

        XCTAssertEqual(zone?.timeZone.identifier, "America/Sao_Paulo")
    }

    func test_should_label_a_system_zone_by_its_city() {
        XCTAssertEqual(TimeZoneCatalog.findTimeZone(named: "sao paulo")?.label, "Sao Paulo")
    }

    func test_should_find_a_zone_by_its_identifier() {
        let zone = TimeZoneCatalog.findTimeZone(named: "asia/kathmandu")

        XCTAssertEqual(zone?.timeZone.identifier, "Asia/Kathmandu")
    }

    func test_should_prefer_a_listed_alias_to_a_system_city() {
        XCTAssertEqual(TimeZoneCatalog.findTimeZone(named: "paris")?.label, "Central Europe")
    }

    func test_should_find_new_zealand_by_its_daylight_abbreviation() {
        XCTAssertEqual(
            TimeZoneCatalog.findTimeZone(named: "nzdt")?.timeZone.identifier,
            "Pacific/Auckland"
        )
    }

    func test_should_find_nothing_for_an_unknown_name() {
        XCTAssertNil(TimeZoneCatalog.findTimeZone(named: "mars"))
    }

    func test_should_give_each_alias_to_one_zone() {
        let aliases = TimeZoneCatalog.manualAliases.flatMap(\.aliases)

        XCTAssertEqual(Set(aliases).count, aliases.count)
    }

    func test_should_build_every_zone() {
        XCTAssertTrue(TimeZoneCatalog.manualAliases.allSatisfy { $0.zone != nil })
    }
}
