import Foundation

/// A model that turns a prompt into text. AI commands depend on this
/// protocol, so that tests inject a fake provider.
protocol LLMProvider: Sendable {
    /// Returns the text chunks of the answer in arrival order. The stream
    /// finishes when the answer is complete, and throws an
    /// `LLMProviderError` when the request fails.
    func streamCompletion(prompt: String) -> AsyncThrowingStream<String, Error>
}

/// Why a request to a language model failed.
enum LLMProviderError: Error, Equatable {
    /// Nothing accepts connections at the base URL.
    case serverNotRunning
    /// The server answered with a non-2xx status, such as 404 for a model
    /// that was never pulled. `message` is the server's explanation, if any.
    case httpError(statusCode: Int, message: String?)
    case timedOut
    /// The server reported an error inside a stream that it had started.
    case streamError(message: String)
    /// The answer is not a well-formed chat completion stream.
    case malformedResponse
    /// The settings name no model, so the request would fail on the server.
    case missingModel
    /// The base URL in the settings is not a URL.
    case invalidBaseURL(String)
    case other(description: String)
}

// The result panel shows `localizedDescription`, which reads as a bare type
// name and case number without these descriptions.
extension LLMProviderError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .serverNotRunning:
            return "No language model server answers. Start one, or fix the base URL in Settings."
        case .httpError(let statusCode, let message):
            guard let message else { return "The language model server returned \(statusCode)." }
            return "The language model server returned \(statusCode): \(message)"
        case .timedOut:
            return "The language model server did not answer in time."
        case .streamError(let message):
            return "The language model reported an error: \(message)"
        case .malformedResponse:
            return "The language model server sent an answer that cannot be read."
        case .missingModel:
            return "Choose a language model in Settings."
        case .invalidBaseURL(let baseURL):
            return "The language model base URL \"\(baseURL)\" is not a URL. Fix it in Settings."
        case .other(let description):
            return description
        }
    }
}

/// Fails every request with one error, such as a setting that cannot form a
/// request.
struct FailingLLMProvider: LLMProvider {
    let error: LLMProviderError

    func streamCompletion(prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.finish(throwing: error) }
    }
}
