import Foundation

/// The app's folder under `~/Library/Application Support`, which holds the
/// files that the app keeps between launches.
enum ApplicationSupportFolder {
    /// Returns the URL of `fileName` in `~/Library/Application Support/Something`.
    static func makeFileURL(named fileName: String) -> URL {
        let supportURL = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        return supportURL.appendingPathComponent("Something", isDirectory: true)
            .appendingPathComponent(fileName)
    }
}
