import Foundation

/// The command line of `emacsclient`, which talks to a running Emacs server.
enum EmacsClient {
    /// The places of `emacsclient`. An app that Finder launches does not get
    /// the `PATH` of the shell.
    static let executableCandidates = [
        "/opt/homebrew/bin/emacsclient",
        "/usr/local/bin/emacsclient",
        "/Applications/Emacs.app/Contents/MacOS/bin/emacsclient",
        "/run/current-system/sw/bin/emacsclient",
    ].map { URL(fileURLWithPath: $0) }

    /// Returns the first of `candidates` that can run, or nil without one.
    static func findExecutable(
        among candidates: [URL] = executableCandidates,
        isExecutable: (URL) -> Bool = { FileManager.default.isExecutableFile(atPath: $0.path) }
    ) -> URL? {
        candidates.first(where: isExecutable)
    }

    /// The arguments that show the heading in the current frame, without
    /// waiting for the user to finish with the buffer.
    static func makeOpenArguments(for location: OrgTaskLocation) -> [String] {
        ["--no-wait", "+\(location.lineNumber)", location.fileURL.path]
    }

    /// The arguments that evaluate `expression` in Emacs and print its value,
    /// without a frame.
    static func makeEvaluateArguments(for expression: String) -> [String] {
        ["--eval", expression]
    }

    /// `environment` without the variable that makes `emacsclient` start another
    /// editor, or a second Emacs, when no server answers.
    static func makeEnvironment(from environment: [String: String]) -> [String: String] {
        environment.filter { $0.key != "ALTERNATE_EDITOR" }
    }
}
