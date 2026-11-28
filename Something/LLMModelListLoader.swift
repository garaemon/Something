import Foundation

/// Lists the names of the models that the server at a base URL runs. Tests
/// inject a fake.
typealias LLMModelFetcher = @Sendable (URL) async throws -> [String]

/// Where the model list of the settings window stands.
enum LLMModelListState: Equatable {
    case idle
    case loading
    case loaded([String])
    /// The request failed. The text says why, for the settings window.
    case failed(String)

    /// The listed names, or none before the list loads and after a failure.
    var modelNames: [String] {
        guard case .loaded(let modelNames) = self else { return [] }
        return modelNames
    }
}

/// Loads the model list that the settings window offers next to the model
/// field. A failure only shows a message, because a typed name still works.
@MainActor
final class LLMModelListLoader: ObservableObject {
    @Published private(set) var state = LLMModelListState.idle

    private let fetchModelNames: LLMModelFetcher
    private var fetchTask: Task<Void, Never>?

    init(fetchModelNames: @escaping LLMModelFetcher) {
        self.fetchModelNames = fetchModelNames
    }

    deinit {
        fetchTask?.cancel()
    }

    /// Shows `loading` at once, then the models of the server at
    /// `baseURLText`, or why they could not be listed. Replaces a request
    /// that is still running, whose late answer is dropped. Returns the task
    /// of the request, which tests await.
    @discardableResult
    func refresh(baseURL baseURLText: String) -> Task<Void, Never>? {
        fetchTask?.cancel()
        guard let baseURL = Self.parseBaseURL(baseURLText) else {
            fetchTask = nil
            state = .failed("The base URL is not an http or https URL.")
            return nil
        }
        state = .loading
        let fetchModelNames = self.fetchModelNames
        let newTask = Task { [weak self] in
            let newState: LLMModelListState
            do {
                newState = .loaded(try await fetchModelNames(baseURL))
            } catch {
                newState = .failed(Self.describe(error))
            }
            guard !Task.isCancelled else { return }
            self?.state = newState
        }
        fetchTask = newTask
        return newTask
    }

    /// Returns the URL of `text` without surrounding spaces, or nil unless it
    /// is an http or https URL with a host.
    static func parseBaseURL(_ text: String) -> URL? {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmedText),
            let scheme = url.scheme?.lowercased(),
            ["http", "https"].contains(scheme),
            url.host?.isEmpty == false
        else { return nil }
        return url
    }

    /// Explains a failed request in a sentence for the settings window.
    static func describe(_ error: Error) -> String {
        guard let providerError = error as? LLMProviderError else {
            return error.localizedDescription
        }
        switch providerError {
        case .serverNotRunning:
            return "No server answers at the base URL."
        case .httpError(let statusCode, let message):
            let summary = "The server answered with HTTP status \(statusCode)."
            guard let message else { return summary }
            return "\(summary) \(message)"
        case .timedOut:
            return "The server did not answer in time."
        case .malformedResponse:
            return "The server's answer is not a model list."
        case .streamError(let message):
            return message
        case .missingModel, .invalidBaseURL:
            // Listing needs no model name, and a base URL that is not http or
            // https is rejected before the request, so these only pass through.
            return providerError.localizedDescription
        case .other(let description):
            return description
        }
    }
}
