import XCTest

@testable import Something

final class TimeZoneConversionSourceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_925_600)

    private func makeSource(copyText: @escaping (String) -> Void = { _ in }) -> TimeZoneConversionSource {
        TimeZoneConversionSource(
            now: { [now] in now },
            localTimeZone: TimeZone(identifier: "Asia/Tokyo")!,
            copyText: copyText
        )
    }

    func test_should_list_the_converted_time() {
        let names = makeSource().makeCandidates(matching: "5pm pst in jst").map(\.name)

        XCTAssertEqual(names, ["= 10:00 JST (Fri, Dec 11)"])
    }

    func test_should_list_nothing_for_a_non_conversion() {
        XCTAssertTrue(makeSource().makeCandidates(matching: "5pm").isEmpty)
    }

    func test_should_tag_the_result_as_time_zone() {
        let kinds = makeSource().makeCandidates(matching: "5pm pst in jst").map(\.kind)

        XCTAssertEqual(kinds, [.timeZone])
    }

    func test_should_copy_the_result_on_default_action() {
        var copiedTexts: [String] = []
        let source = makeSource(copyText: { copiedTexts.append($0) })

        source.makeCandidates(matching: "5pm pst in jst").first?.defaultAction?.perform()

        XCTAssertEqual(copiedTexts, ["10:00 JST (Fri, Dec 11)"])
    }
}
