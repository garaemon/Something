import os

/// The log of language model requests, for debugging a lookup that shows no
/// answer. Read it in Console.app, or in a terminal:
///
///     log stream --predicate 'subsystem == "com.garaemon.Something"' --level debug
enum LLMLog {
    static let logger = Logger(subsystem: "com.garaemon.Something", category: "llm")
    /// The longest part of a stream line that one log message shows.
    static let maximumLineLength = 500
    /// How many skipped `data:` lines a request logs at the info level. The
    /// rest go to the debug level, so that a long reasoning stream does not
    /// flood the log.
    static let skippedLineInfoLimit = 3
}
