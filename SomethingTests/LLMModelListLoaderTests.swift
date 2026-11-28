import XCTest

@testable import Something

@MainActor
final class LLMModelListLoaderTests: XCTestCase {
    private let baseURLText = "http://localhost:11434/v1"

    func test_should_be_idle_before_a_refresh() {
        let loader = LLMModelListLoader(fetchModelNames: { _ in [] })

        XCTAssertEqual(loader.state, .idle)
        XCTAssertEqual(loader.state.modelNames, [])
    }

    func test_should_be_loading_as_soon_as_a_refresh_starts() {
        let gate = AsyncStream<Void>.makeStream()
        let loader = LLMModelListLoader(fetchModelNames: { _ in
            for await _ in gate.stream {}
            return []
        })

        loader.refresh(baseURL: baseURLText)

        XCTAssertEqual(loader.state, .loading)
        gate.continuation.finish()
    }

    func test_should_list_the_fetched_names() async {
        let loader = LLMModelListLoader(fetchModelNames: { _ in ["gemma3", "llama3"] })

        await loader.refresh(baseURL: baseURLText)?.value

        XCTAssertEqual(loader.state, .loaded(["gemma3", "llama3"]))
        XCTAssertEqual(loader.state.modelNames, ["gemma3", "llama3"])
    }

    func test_should_fetch_from_the_trimmed_base_url() async {
        let box = BaseURLBox()
        let loader = LLMModelListLoader(fetchModelNames: { baseURL in
            box.baseURL = baseURL
            return []
        })

        await loader.refresh(baseURL: "  http://localhost:1234/v1 ")?.value

        XCTAssertEqual(box.baseURL?.absoluteString, "http://localhost:1234/v1")
    }

    func test_should_explain_why_the_fetch_failed() async {
        let loader = LLMModelListLoader(fetchModelNames: { _ in
            throw LLMProviderError.serverNotRunning
        })

        await loader.refresh(baseURL: baseURLText)?.value

        XCTAssertEqual(loader.state, .failed("No server answers at the base URL."))
        XCTAssertEqual(loader.state.modelNames, [])
    }

    func test_should_fail_without_a_request_for_an_invalid_base_url() {
        let box = BaseURLBox()
        let loader = LLMModelListLoader(fetchModelNames: { baseURL in
            box.baseURL = baseURL
            return []
        })

        let task = loader.refresh(baseURL: "localhost:11434")

        XCTAssertNil(task)
        XCTAssertEqual(loader.state, .failed("The base URL is not an http or https URL."))
        XCTAssertNil(box.baseURL)
    }

    func test_should_drop_the_late_answer_of_a_replaced_refresh() async {
        let gate = AsyncStream<Void>.makeStream()
        let loader = LLMModelListLoader(fetchModelNames: { baseURL in
            guard baseURL.port == 11434 else { return ["new"] }
            // Answers even after the cancel, as a server that answers late would.
            for await _ in gate.stream {}
            return ["old"]
        })
        let replacedTask = loader.refresh(baseURL: baseURLText)

        await loader.refresh(baseURL: "http://localhost:1234/v1")?.value
        gate.continuation.finish()
        await replacedTask?.value

        XCTAssertEqual(loader.state, .loaded(["new"]))
    }

    func test_should_accept_only_http_and_https_base_urls_with_a_host() {
        XCTAssertNotNil(LLMModelListLoader.parseBaseURL("http://localhost:11434/v1"))
        XCTAssertNotNil(LLMModelListLoader.parseBaseURL("HTTPS://example.test/v1"))
        XCTAssertNil(LLMModelListLoader.parseBaseURL(""))
        XCTAssertNil(LLMModelListLoader.parseBaseURL("ftp://localhost/v1"))
        XCTAssertNil(LLMModelListLoader.parseBaseURL("http:///v1"))
    }

    func test_should_describe_each_provider_error() {
        XCTAssertEqual(
            LLMModelListLoader.describe(LLMProviderError.httpError(statusCode: 404, message: nil)),
            "The server answered with HTTP status 404."
        )
        XCTAssertEqual(
            LLMModelListLoader.describe(
                LLMProviderError.httpError(statusCode: 401, message: "Unauthorized")
            ),
            "The server answered with HTTP status 401. Unauthorized"
        )
        XCTAssertEqual(
            LLMModelListLoader.describe(LLMProviderError.timedOut),
            "The server did not answer in time."
        )
        XCTAssertEqual(
            LLMModelListLoader.describe(LLMProviderError.malformedResponse),
            "The server's answer is not a model list."
        )
        XCTAssertEqual(
            LLMModelListLoader.describe(LLMProviderError.other(description: "offline")),
            "offline"
        )
    }
}

private final class BaseURLBox: @unchecked Sendable {
    var baseURL: URL?
}
