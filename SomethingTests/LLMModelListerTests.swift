import XCTest

@testable import Something

final class LLMModelListerTests: XCTestCase {
    private let baseURL = URL(string: "http://localhost:11434/v1")!

    private func makeLister(
        timeout: TimeInterval = 10,
        transport: @escaping LLMDataTransport
    ) -> LLMModelLister {
        LLMModelLister(baseURL: baseURL, timeout: timeout, transport: transport)
    }

    private func makeResponse(statusCode: Int = 200, body: String) -> LLMHTTPDataResponse {
        LLMHTTPDataResponse(statusCode: statusCode, data: Data(body.utf8))
    }

    func test_should_list_the_model_ids_sorted_by_name() async throws {
        let body = #"{"object":"list","data":[{"id":"qwen3:8b"},{"id":"gemma3"},{"id":"llama3"}]}"#
        let response = makeResponse(body: body)
        let lister = makeLister { _ in response }

        let modelNames = try await lister.fetchModelNames()

        XCTAssertEqual(modelNames, ["gemma3", "llama3", "qwen3:8b"])
    }

    func test_should_get_the_models_path_under_the_base_url() async throws {
        let box = ListRequestBox()
        let response = makeResponse(body: #"{"data":[]}"#)
        let lister = makeLister(timeout: 7) { request in
            box.request = request
            return response
        }

        _ = try await lister.fetchModelNames()

        let request = try XCTUnwrap(box.request)
        XCTAssertEqual(request.url?.absoluteString, "http://localhost:11434/v1/models")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.timeoutInterval, 7)
    }

    func test_should_report_http_error_with_the_server_message() async {
        let response = makeResponse(statusCode: 404, body: #"{"error":"404 page not found"}"#)
        let lister = makeLister { _ in response }

        await assertThrows(.httpError(statusCode: 404, message: "404 page not found"), from: lister)
    }

    func test_should_report_no_message_for_an_empty_error_body() async {
        let response = makeResponse(statusCode: 500, body: "")
        let lister = makeLister { _ in response }

        await assertThrows(.httpError(statusCode: 500, message: nil), from: lister)
    }

    func test_should_report_server_not_running_when_connection_is_refused() async {
        let lister = makeLister { _ in throw URLError(.cannotConnectToHost) }

        await assertThrows(.serverNotRunning, from: lister)
    }

    func test_should_report_timeout() async {
        let lister = makeLister { _ in throw URLError(.timedOut) }

        await assertThrows(.timedOut, from: lister)
    }

    func test_should_report_malformed_response_for_a_body_that_is_not_a_model_list() async {
        let response = makeResponse(body: "<html>Not Found</html>")
        let lister = makeLister { _ in response }

        await assertThrows(.malformedResponse, from: lister)
    }

    private func assertThrows(
        _ expected: LLMProviderError,
        from lister: LLMModelLister,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await lister.fetchModelNames()
            XCTFail("Expected \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? LLMProviderError, expected, file: file, line: line)
        }
    }
}

final class LLMModelListParserTests: XCTestCase {
    private func parse(_ json: String) throws -> [String] {
        try LLMModelListParser.parseModelNames(from: Data(json.utf8))
    }

    func test_should_read_the_ids_of_the_data_list() throws {
        XCTAssertEqual(try parse(#"{"data":[{"id":"b","object":"model"},{"id":"a"}]}"#), ["a", "b"])
    }

    func test_should_return_no_names_for_an_empty_list() throws {
        XCTAssertEqual(try parse(#"{"data":[]}"#), [])
    }

    func test_should_drop_duplicates_and_entries_without_a_name() throws {
        let json = #"{"data":[{"id":"gemma3"},{"id":""},{"object":"model"},{"id":"gemma3"}]}"#

        XCTAssertEqual(try parse(json), ["gemma3"])
    }

    func test_should_sort_numbers_in_names_as_finder_does() throws {
        let json = #"{"data":[{"id":"model-10"},{"id":"model-2"}]}"#

        XCTAssertEqual(try parse(json), ["model-2", "model-10"])
    }

    func test_should_reject_json_without_a_data_list() {
        XCTAssertThrowsError(try parse(#"{"models":[{"name":"gemma3"}]}"#)) { error in
            XCTAssertEqual(error as? LLMProviderError, .malformedResponse)
        }
    }

    func test_should_reject_a_body_that_is_not_json() {
        XCTAssertThrowsError(try parse("not json")) { error in
            XCTAssertEqual(error as? LLMProviderError, .malformedResponse)
        }
    }
}

private final class ListRequestBox: @unchecked Sendable {
    var request: URLRequest?
}
