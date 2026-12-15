import Foundation

/// Why the text of the quicklink editor does not make a quicklink.
enum QuicklinkValidationError: Error, Equatable {
    case emptyName
    /// The launcher matches the name against the first query word only, so a
    /// name with a space never matches.
    case nameWithWhitespace
    /// Another quicklink has the name in some case. The launcher compares
    /// names without case.
    case duplicateName
    case invalidURL

    /// One sentence for the settings window.
    var message: String {
        switch self {
        case .emptyName:
            return "Enter a name."
        case .nameWithWhitespace:
            return "A name must be one word."
        case .duplicateName:
            return "Another quicklink has this name."
        case .invalidURL:
            return "Enter a URL with a scheme, such as https://example.com/?q={query}."
        }
    }
}

/// The fields of the quicklink editor as the user typed them.
struct QuicklinkDraft: Equatable {
    var name: String
    var url: String
    /// A bundle identifier or the path of an application, or nil for the
    /// default application.
    var application: String?

    init(name: String = "", url: String = "", application: String? = nil) {
        self.name = name
        self.url = url
        self.application = application
    }

    init(_ quicklink: Quicklink) {
        self.init(name: quicklink.name, url: quicklink.url, application: quicklink.application)
    }

    /// Returns the quicklink with the name and the URL trimmed, or the first
    /// problem. `otherNames` are the names of the other quicklinks.
    func validate(otherNames: [String]) -> Result<Quicklink, QuicklinkValidationError> {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return .failure(.emptyName) }
        guard !trimmedName.contains(where: \.isWhitespace) else {
            return .failure(.nameWithWhitespace)
        }
        let lowercasedName = trimmedName.lowercased()
        guard !otherNames.contains(where: { $0.lowercased() == lowercasedName }) else {
            return .failure(.duplicateName)
        }
        let quicklink = Quicklink(name: trimmedName, url: trimmedURL, application: application)
        // A query fills the placeholder, so the URL is checked as the launcher
        // would open it. A URL without a scheme parses as a relative path.
        guard quicklink.makeURL(query: "query")?.scheme != nil else {
            return .failure(.invalidURL)
        }
        return .success(quicklink)
    }
}
