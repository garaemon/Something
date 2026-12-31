import Foundation

/// Lists the tasks of the org directory.
struct OrgTaskCatalog {
    /// Returns the current tasks under the given org directory. Runs on a
    /// background queue.
    let loadTasks: (URL) -> [OrgTask]

    /// Returns a catalog that reads the Org files of the directory.
    static func makeDefault() -> OrgTaskCatalog {
        OrgTaskCatalog(loadTasks: { scanTasks(in: $0, calendar: Calendar(identifier: .gregorian)) })
    }

    /// Returns the tasks of the files that the agenda reads: the `.org` files
    /// directly in the org directory, in `org-roam/`, and in `org-roam/daily/`.
    /// Skips a file that cannot be read.
    static func scanTasks(in orgDirectory: URL, calendar: Calendar) -> [OrgTask] {
        let roamDirectory = orgDirectory.appendingPathComponent("org-roam", isDirectory: true)
        let dailyDirectory = roamDirectory.appendingPathComponent("daily", isDirectory: true)
        let parser = OrgTaskParser(calendar: calendar)
        return [orgDirectory, roamDirectory, dailyDirectory]
            .flatMap(listOrgFiles)
            .flatMap { fileURL in
                let text = try? String(contentsOf: fileURL, encoding: .utf8)
                return text.map { parser.parse($0, of: fileURL) } ?? []
            }
    }

    // Hidden files include the `.#note.org` lock files of Emacs.
    private static func listOrgFiles(in directory: URL) -> [URL] {
        let files = try? FileManager.default.contentsOfDirectory(
            at: directory.resolvingSymlinksInPath(),
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        )
        return (files ?? [])
            .filter { $0.pathExtension == "org" }
            .sorted { $0.path < $1.path }
    }
}
