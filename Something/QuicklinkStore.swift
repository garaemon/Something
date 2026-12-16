import Foundation

/// The outcome of reading the quicklinks file.
enum QuicklinkLoadResult: Equatable {
    case loaded([Quicklink])
    /// The file exists but cannot be read or parsed. Holds the reason.
    case failed(String)
}

/// Reads and writes the quicklinks of one JSON file.
struct QuicklinkStore {
    let fileURL: URL

    /// Returns the store at `~/Library/Application Support/Something/quicklinks.json`.
    static func makeDefault() -> QuicklinkStore {
        QuicklinkStore(fileURL: ApplicationSupportFolder.makeFileURL(named: "quicklinks.json"))
    }

    /// Reads the file again. A missing file means no quicklinks, and any other
    /// failure comes back as `.failed`, so that the launcher can show it.
    func load() -> QuicklinkLoadResult {
        do {
            let data = try Data(contentsOf: fileURL)
            return .loaded(try JSONDecoder().decode([Quicklink].self, from: data))
        } catch CocoaError.fileReadNoSuchFile {
            return .loaded([])
        } catch {
            return .failed(Self.describe(error))
        }
    }

    /// Writes `quicklinks` to the file as indented JSON, creating its folder
    /// when missing. A symbolic link stays a link, and its target gets the
    /// JSON. Throws when the folder or the file cannot be written.
    func save(_ quicklinks: [Quicklink]) throws {
        let encoder = JSONEncoder()
        // Indented, because the user may still edit the file by hand.
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        let data = try encoder.encode(quicklinks)
        // An atomic write renames a new file over the path, which would
        // replace a link, such as one into a dotfiles repository.
        let targetURL = Self.findLinkTarget(of: fileURL)
        try FileManager.default.createDirectory(
            at: targetURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: targetURL, options: .atomic)
    }

    // resolvingSymlinksInPath() returns a link whose target is missing as it
    // is, so the links are followed by hand. The limit stops a link cycle.
    private static func findLinkTarget(of url: URL, remainingLinkCount: Int = 32) -> URL {
        guard remainingLinkCount > 0,
            let destinationPath = try? FileManager.default.destinationOfSymbolicLink(
                atPath: url.path
            )
        else {
            return url
        }
        // The folder of the link is resolved first, because ".." in a relative
        // target leaves the real folder, not a linked one on the way.
        let destinationURL = URL(
            fileURLWithPath: destinationPath,
            relativeTo: url.deletingLastPathComponent().resolvingSymlinksInPath()
        ).standardizedFileURL
        return findLinkTarget(of: destinationURL, remainingLinkCount: remainingLinkCount - 1)
    }

    // DecodingError.localizedDescription only says the data is in the wrong format.
    private static func describe(_ error: Error) -> String {
        guard let decodingError = error as? DecodingError else {
            return error.localizedDescription
        }
        switch decodingError {
        case .dataCorrupted(let context), .keyNotFound(_, let context),
            .typeMismatch(_, let context), .valueNotFound(_, let context):
            let path = context.codingPath.map(\.stringValue).joined(separator: ".")
            let location = path.isEmpty ? "" : " at \(path)"
            return "\(context.debugDescription)\(location)"
        @unknown default:
            return error.localizedDescription
        }
    }
}
