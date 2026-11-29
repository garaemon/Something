import Foundation
import os

/// The status code and the body lines of an HTTP response.
struct LLMHTTPResponse {
    let statusCode: Int
    let lines: AsyncThrowingStream<String, Error>
}

/// Sends a request and returns the response as soon as its headers arrive.
/// Tests inject a fake so that they never touch the network.
typealias LLMLineTransport = @Sendable (URLRequest) async throws -> LLMHTTPResponse

/// How long a reasoning model thinks before it answers, sent as the
/// `reasoning_effort` of the request.
enum LLMReasoningEffort: String {
    /// Skips the thinking. A reasoning model such as gemma4 otherwise streams
    /// its thinking for over 10 s before the first word of the answer.
    case disabled = "none"
    case low
    case medium
    case high
}

/// A client of the OpenAI-compatible chat endpoint that Ollama, LM Studio,
/// and the llama.cpp server serve on localhost.
struct LocalLLMProvider: LLMProvider {
    /// The first request after an idle period waits for the runtime to load
    /// the model. `URLRequest` applies this limit between received bytes.
    static let defaultTimeout: TimeInterval = 300

    let baseURL: URL
    let modelName: String
    /// Nil leaves the choice to the server.
    let reasoningEffort: LLMReasoningEffort?
    let timeout: TimeInterval
    let transport: LLMLineTransport

    init(
        baseURL: URL,
        modelName: String,
        reasoningEffort: LLMReasoningEffort? = nil,
        timeout: TimeInterval = LocalLLMProvider.defaultTimeout,
        transport: @escaping LLMLineTransport = LocalLLMProvider.sendWithURLSession
    ) {
        self.baseURL = baseURL
        self.modelName = modelName
        self.reasoningEffort = reasoningEffort
        self.timeout = timeout
        self.transport = transport
    }

    func streamCompletion(prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await self.stream(prompt: prompt, into: continuation)
                    continuation.finish()
                } catch {
                    let mappedError = Self.mapToProviderError(error)
                    if !(mappedError is CancellationError) {
                        LLMLog.logger.error(
                            "Request failed: \(String(describing: mappedError), privacy: .public)"
                        )
                    }
                    continuation.finish(throwing: mappedError)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Sends the request through `URLSession`. The `lines` of the response
    /// skip empty lines, which the parser would skip anyway.
    @Sendable
    static func sendWithURLSession(_ request: URLRequest) async throws -> LLMHTTPResponse {
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw LLMProviderError.malformedResponse
        }
        let lines = AsyncThrowingStream<String, Error> { continuation in
            let task = Task {
                do {
                    for try await line in bytes.lines { continuation.yield(line) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        return LLMHTTPResponse(statusCode: httpResponse.statusCode, lines: lines)
    }

    /// Converts a transport error to an `LLMProviderError`. A
    /// `CancellationError` passes through, so that a caller that cancelled the
    /// stream does not see it as a failure.
    static func mapToProviderError(_ error: Error) -> Error {
        if error is LLMProviderError || error is CancellationError { return error }
        guard let urlError = error as? URLError else {
            return LLMProviderError.other(description: error.localizedDescription)
        }
        switch urlError.code {
        case .cannotConnectToHost, .cannotFindHost:
            return LLMProviderError.serverNotRunning
        case .timedOut:
            return LLMProviderError.timedOut
        default:
            return LLMProviderError.other(description: urlError.localizedDescription)
        }
    }

    private func stream(
        prompt: String,
        into continuation: AsyncThrowingStream<String, Error>.Continuation
    ) async throws {
        // Reported here, because a server answers an empty model with an
        // error that does not point at the settings.
        guard !modelName.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw LLMProviderError.missingModel
        }
        let request = try makeRequest(prompt: prompt)
        let logger = LLMLog.logger
        let startDate = Date()
        let urlText = request.url?.absoluteString ?? ""
        logger.info("POST \(urlText, privacy: .public) model=\(modelName, privacy: .public)")
        let response = try await transport(request)
        logger.info(
            "HTTP \(response.statusCode) after \(Self.elapsed(since: startDate), privacy: .public)"
        )
        guard (200..<300).contains(response.statusCode) else {
            throw try await makeHTTPError(response)
        }
        try await forwardText(of: response, startDate: startDate, into: continuation)
    }

    /// Yields the text chunks of a successful response until `[DONE]`.
    private func forwardText(
        of response: LLMHTTPResponse,
        startDate: Date,
        into continuation: AsyncThrowingStream<String, Error>.Continuation
    ) async throws {
        let logger = LLMLog.logger
        var counts = StreamCounts()
        for try await line in response.lines {
            let event: ChatCompletionStreamEvent
            do {
                event = try ChatCompletionStreamParser.parse(line: line)
            } catch {
                logger.error("Unreadable line: \(Self.excerpt(of: line), privacy: .public)")
                throw error
            }
            switch event {
            case .text(let chunk):
                if counts.textChunks == 0 {
                    logger.info(
                        "First text after \(Self.elapsed(since: startDate), privacy: .public)"
                    )
                }
                counts.textChunks += 1
                continuation.yield(chunk)
            case .done:
                let elapsed = Self.elapsed(since: startDate)
                logger.info(
                    "Done after \(elapsed, privacy: .public): \(counts.summary, privacy: .public)"
                )
                return
            case .skip:
                logSkipped(line: line, counts: &counts)
            }
        }
        logger.error("The stream ended without [DONE]: \(counts.summary, privacy: .public)")
        // The server must end the answer with [DONE]; a cut connection looks
        // like a clean end otherwise.
        throw LLMProviderError.malformedResponse
    }

    // A data line without text is usually a role or finish chunk, but a
    // reasoning model streams its thinking this way, under a field such as
    // `reasoning_content`, before the first word of the answer.
    private func logSkipped(line: String, counts: inout StreamCounts) {
        guard line.hasPrefix("data:") else { return }
        counts.skippedDataLines += 1
        let excerpt = Self.excerpt(of: line)
        if counts.skippedDataLines <= LLMLog.skippedLineInfoLimit {
            LLMLog.logger.info("Data line without text: \(excerpt, privacy: .public)")
        } else {
            LLMLog.logger.debug("Data line without text: \(excerpt, privacy: .public)")
        }
    }

    private static func excerpt(of line: String) -> String {
        String(line.prefix(LLMLog.maximumLineLength))
    }

    private static func elapsed(since startDate: Date) -> String {
        String(format: "%.2f s", Date().timeIntervalSince(startDate))
    }

    private func makeRequest(prompt: String) throws -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent("chat/completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let baseBody: [String: Any] = [
            "model": modelName,
            "stream": true,
            "messages": [["role": "user", "content": prompt]],
        ]
        let body = baseBody.merging(
            reasoningEffort.map { ["reasoning_effort": $0.rawValue] } ?? [:],
            uniquingKeysWith: { _, added in added }
        )
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private func makeHTTPError(_ response: LLMHTTPResponse) async throws -> LLMProviderError {
        var bodyLines: [String] = []
        for try await line in response.lines { bodyLines.append(line) }
        let bodyText = bodyLines.joined(separator: "\n")
        return .httpError(
            statusCode: response.statusCode,
            message: Self.extractErrorMessage(from: bodyText)
        )
    }

    /// Falls back to the raw body when it is not an error JSON. Returns nil
    /// for an empty body.
    static func extractErrorMessage(from bodyText: String) -> String? {
        guard !bodyText.isEmpty else { return nil }
        return ChatCompletionErrorMessage.extract(from: Data(bodyText.utf8)) ?? bodyText
    }
}

/// What one request received, for the log.
private struct StreamCounts {
    var textChunks = 0
    var skippedDataLines = 0

    var summary: String {
        "\(textChunks) text chunks, \(skippedDataLines) data lines without text"
    }
}
