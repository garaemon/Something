import XCTest

@testable import Something

final class TimeZoneConversionTests: XCTestCase {
    // Thu, Dec 10, 2026 18:00 UTC, which is Fri, Dec 11 03:00 in Tokyo.
    private let winterNow = Date(timeIntervalSince1970: 1_796_925_600)
    // Fri, Jul 10, 2026 18:00 UTC, while Los Angeles keeps daylight saving time.
    private let summerNow = Date(timeIntervalSince1970: 1_783_706_400)
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    private func convert(_ query: String, now: Date? = nil) -> TimeZoneConversionResult? {
        TimeZoneConversion.convert(query, now: now ?? winterNow, localTimeZone: tokyo)
    }

    func test_should_convert_pacific_time_to_japan_time() {
        XCTAssertEqual(convert("5pm pst in jst")?.resultText, "10:00 JST (Fri, Dec 11)")
    }

    func test_should_read_the_time_on_the_day_of_now_in_the_source_zone() {
        XCTAssertEqual(convert("17:30 utc to jst")?.resultText, "02:30 JST (Fri, Dec 11)")
    }

    func test_should_read_a_time_without_a_source_zone_in_the_local_zone() {
        XCTAssertEqual(convert("9am in utc")?.resultText, "00:00 UTC (Fri, Dec 11)")
    }

    func test_should_convert_now() {
        XCTAssertEqual(convert("now in utc")?.resultText, "18:00 UTC (Thu, Dec 10)")
    }

    func test_should_follow_daylight_saving_time() {
        XCTAssertEqual(convert("12pm pst in utc", now: summerNow)?.resultText, "19:00 UTC (Fri, Jul 10)")
    }

    func test_should_keep_the_minutes_of_a_time_that_daylight_saving_time_skips() {
        // Sun, Mar 8, 2026 18:00 UTC; Los Angeles skipped 2:00 through 2:59 that day.
        let springForwardNow = Date(timeIntervalSince1970: 1_772_992_800)

        XCTAssertEqual(
            convert("2:30 pst in utc", now: springForwardNow)?.resultText,
            "10:30 UTC (Sun, Mar 8)"
        )
    }

    func test_should_read_a_time_that_daylight_saving_time_repeats_as_the_first_one() {
        // Sun, Nov 1, 2026 18:00 UTC; Los Angeles went through 1:00 to 1:59 twice that day.
        let fallBackNow = Date(timeIntervalSince1970: 1_793_556_000)

        XCTAssertEqual(
            convert("1:30 pst in utc", now: fallBackNow)?.resultText,
            "08:30 UTC (Sun, Nov 1)"
        )
    }

    func test_should_accept_zones_of_several_words() {
        XCTAssertEqual(convert("9:30 new york in london")?.resultText, "14:30 London (Thu, Dec 10)")
    }

    func test_should_accept_a_space_before_pm() {
        XCTAssertEqual(convert("5 pm pst in jst")?.timeText, "10:00")
    }

    func test_should_accept_local_as_the_target() {
        XCTAssertEqual(convert("17:30 utc to local")?.resultText, "02:30 JST (Fri, Dec 11)")
    }

    func test_should_label_the_local_zone_as_the_catalog_does() {
        let berlin = TimeZone(identifier: "Europe/Berlin")!

        let result = TimeZoneConversion.convert("17:30 utc to local", now: winterNow, localTimeZone: berlin)

        XCTAssertEqual(result?.zoneLabel, "Central Europe")
    }

    func test_should_label_a_local_zone_outside_the_list_by_its_city() {
        let kathmandu = TimeZone(identifier: "Asia/Kathmandu")!

        let result = TimeZoneConversion.convert("17:30 utc to local", now: winterNow, localTimeZone: kathmandu)

        XCTAssertEqual(result?.zoneLabel, "Kathmandu")
    }

    func test_should_convert_to_a_city_outside_the_list() {
        XCTAssertEqual(convert("12:00 utc in sao paulo")?.resultText, "09:00 Sao Paulo (Thu, Dec 10)")
    }

    func test_should_show_summer_time_in_berlin_without_a_standard_time_label() {
        XCTAssertEqual(
            convert("9am utc in berlin", now: summerNow)?.resultText,
            "11:00 Central Europe (Fri, Jul 10)"
        )
    }

    func test_should_reject_a_unit_conversion() {
        XCTAssertNil(convert("10 km in miles"))
    }

    func test_should_reject_an_unknown_zone() {
        XCTAssertNil(convert("5pm pst in mars"))
    }

    func test_should_reject_an_invalid_time() {
        XCTAssertNil(convert("25:00 utc in jst"))
    }

    func test_should_parse_a_time_with_pm() {
        XCTAssertEqual(ClockTime(parsing: "5:30pm"), ClockTime(hour: 17, minute: 30))
    }

    func test_should_parse_twelve_am_as_midnight() {
        XCTAssertEqual(ClockTime(parsing: "12am"), ClockTime(hour: 0, minute: 0))
    }

    func test_should_parse_twelve_pm_as_noon() {
        XCTAssertEqual(ClockTime(parsing: "12 pm"), ClockTime(hour: 12, minute: 0))
    }

    func test_should_parse_a_24_hour_time() {
        XCTAssertEqual(ClockTime(parsing: "17:05"), ClockTime(hour: 17, minute: 5))
    }

    func test_should_parse_noon() {
        XCTAssertEqual(ClockTime(parsing: "noon"), ClockTime(hour: 12, minute: 0))
    }

    func test_should_parse_midnight() {
        XCTAssertEqual(ClockTime(parsing: "midnight"), ClockTime(hour: 0, minute: 0))
    }

    func test_should_reject_an_hour_over_12_with_pm() {
        XCTAssertNil(ClockTime(parsing: "13pm"))
    }

    func test_should_reject_an_hour_out_of_range() {
        XCTAssertNil(ClockTime(hour: 24, minute: 0))
    }

    func test_should_reject_minutes_over_59() {
        XCTAssertNil(ClockTime(parsing: "5:60"))
    }
}
