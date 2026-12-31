import Foundation

// Runs the real emacsclient. Tests must not run this file, because it talks to
// the Emacs of the developer.
extension EmacsClient {
    /// The longest time that the check of the server may take, because a busy
    /// Emacs answers only once it is idle.
    private static let probeTimeout: TimeInterval = 2

    /// Runs `emacsclient` and blocks until it ends. Returns its exit status and
    /// everything it printed, or nil when it could not start. Without a
    /// `timeout`, it waits for as long as Emacs is busy.
    static func run(
        _ arguments: [String],
        timeout: TimeInterval? = nil
    ) -> (exitStatus: Int32, output: String)? {
        guard let executable = findExecutable() else { return nil }
        let process = Process()
        let outputPipe = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = makeEnvironment(from: ProcessInfo.processInfo.environment)
        process.standardOutput = outputPipe
        process.standardError = outputPipe
        do {
            try process.run()
        } catch {
            NSLog("Failed to run %@: %@", executable.path, error.localizedDescription)
            return nil
        }
        if let timeout {
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if process.isRunning { process.terminate() }
            }
        }
        let output = outputPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(bytes: output, encoding: .utf8) ?? "")
    }

    /// Whether an Emacs server answers right now. Blocks for up to 2 seconds.
    static func isServerRunning() -> Bool {
        run(makeEvaluateArguments(for: "t"), timeout: probeTimeout)?.exitStatus == 0
    }
}
