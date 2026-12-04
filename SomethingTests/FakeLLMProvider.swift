import Foundation

@testable import Something

/// Records the prompts and answers each one with fixed chunks.
final class FakeLLMProvider: LLMProvider, @unchecked Sendable {
    private(set) var prompts: [String] = []
    private let chunks: [String]

    init(chunks: [String]) {
        self.chunks = chunks
    }

    func streamCompletion(prompt: String) -> AsyncThrowingStream<String, Error> {
        prompts.append(prompt)
        let answerChunks = self.chunks
        return AsyncThrowingStream { continuation in
            answerChunks.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }
}
