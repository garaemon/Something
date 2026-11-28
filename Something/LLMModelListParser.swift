import Foundation

/// Reads the model names from the answer of `GET <base URL>/models`, the
/// OpenAI-compatible model list that Ollama, LM Studio, and the llama.cpp
/// server serve.
enum LLMModelListParser {
    private struct ModelList: Decodable {
        let data: [ModelEntry]
    }

    private struct ModelEntry: Decodable {
        let id: String?
    }

    /// Returns the `id` of each entry of `{"data":[{"id":...}]}`, without
    /// duplicates and empty names, sorted as Finder sorts names. Throws
    /// `LLMProviderError.malformedResponse` for JSON without a `data` list.
    static func parseModelNames(from jsonData: Data) throws -> [String] {
        guard let modelList = try? JSONDecoder().decode(ModelList.self, from: jsonData) else {
            throw LLMProviderError.malformedResponse
        }
        var seenNames = Set<String>()
        let modelNames = modelList.data.compactMap(\.id).filter {
            !$0.isEmpty && seenNames.insert($0).inserted
        }
        return ApplicationMatcher.sortByName(modelNames, name: { $0 })
    }
}
