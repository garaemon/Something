import Foundation

/// The status code and the whole body of an HTTP response.
struct LLMHTTPDataResponse {
    let statusCode: Int
    let data: Data
}

/// Sends a request and returns the whole response. Tests inject a fake so that
/// they never touch the network.
typealias LLMDataTransport = @Sendable (URLRequest) async throws -> LLMHTTPDataResponse

/// Asks the local OpenAI-compatible server which models it can run.
///
/// Only `GET <base URL>/models` is used. Ollama serves it under `/v1` as well
/// as its own `/api/tags`, and LM Studio and the llama.cpp server serve only
/// the OpenAI path, so one request under the configured base URL covers all
/// three without guessing where a server keeps a native API.
struct LLMModelLister {
    /// Listing the models reads the model folder only, without loading a
    /// model, so a server that is up answers quickly.
    static let defaultTimeout: TimeInterval = 10

    let baseURL: URL
    let timeout: TimeInterval
    let transport: LLMDataTransport

    init(
        baseURL: URL,
        timeout: TimeInterval = LLMModelLister.defaultTimeout,
        transport: @escaping LLMDataTransport = LLMModelLister.sendWithURLSession
    ) {
        self.baseURL = baseURL
        self.timeout = timeout
        self.transport = transport
    }

    /// Returns the names of the models that the server lists. Throws an
    /// `LLMProviderError` when the request fails, or a `CancellationError`
    /// when the caller cancelled it.
    func fetchModelNames() async throws -> [String] {
        do {
            let response = try await transport(makeRequest())
            guard (200..<300).contains(response.statusCode) else {
                throw LLMProviderError.httpError(
                    statusCode: response.statusCode,
                    message: LocalLLMProvider.extractErrorMessage(
                        from: String(bytes: response.data, encoding: .utf8) ?? ""
                    )
                )
            }
            return try LLMModelListParser.parseModelNames(from: response.data)
        } catch {
            throw LocalLLMProvider.mapToProviderError(error)
        }
    }

    @Sendable
    static func sendWithURLSession(_ request: URLRequest) async throws -> LLMHTTPDataResponse {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw LLMProviderError.malformedResponse
        }
        return LLMHTTPDataResponse(statusCode: httpResponse.statusCode, data: data)
    }

    private func makeRequest() -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent("models"))
        request.httpMethod = "GET"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}
