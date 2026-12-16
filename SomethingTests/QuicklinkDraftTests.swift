import XCTest

@testable import Something

final class QuicklinkDraftTests: XCTestCase {
    private func validate(
        name: String = "gh",
        url: String = "https://github.com/search?q={query}",
        application: String? = nil,
        otherNames: [String] = []
    ) -> Result<Quicklink, QuicklinkValidationError> {
        QuicklinkDraft(name: name, url: url, application: application)
            .validate(otherNames: otherNames)
    }

    func test_should_accept_a_valid_draft() {
        XCTAssertEqual(
            validate(application: "com.apple.Safari"),
            .success(
                Quicklink(
                    name: "gh",
                    url: "https://github.com/search?q={query}",
                    application: "com.apple.Safari"
                )
            )
        )
    }

    func test_should_trim_the_name_and_the_url() {
        XCTAssertEqual(
            validate(name: " gh ", url: " https://github.com\n"),
            .success(Quicklink(name: "gh", url: "https://github.com"))
        )
    }

    func test_should_reject_an_empty_name() {
        XCTAssertEqual(validate(name: "  "), .failure(.emptyName))
    }

    func test_should_reject_a_name_with_whitespace() {
        XCTAssertEqual(validate(name: "git hub"), .failure(.nameWithWhitespace))
    }

    func test_should_reject_a_duplicate_name_in_any_case() {
        XCTAssertEqual(validate(name: "GH", otherNames: ["gh"]), .failure(.duplicateName))
    }

    func test_should_reject_a_url_that_does_not_parse() {
        XCTAssertEqual(validate(url: "http://exa mple.com/{query}"), .failure(.invalidURL))
    }

    func test_should_reject_a_url_without_a_scheme() {
        XCTAssertEqual(validate(url: "github.com"), .failure(.invalidURL))
    }

    func test_should_explain_every_validation_error() {
        let errors: [QuicklinkValidationError] = [
            .emptyName, .nameWithWhitespace, .duplicateName, .invalidURL,
        ]

        XCTAssertEqual(Set(errors.map(\.message)).count, errors.count)
    }

    func test_should_start_from_an_existing_quicklink() {
        let quicklink = Quicklink(name: "dl", url: "file:///tmp", application: "/A.app")

        XCTAssertEqual(QuicklinkDraft(quicklink).validate(otherNames: []), .success(quicklink))
    }
}
