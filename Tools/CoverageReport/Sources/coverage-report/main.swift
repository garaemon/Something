// Prints the line coverage of an Xcode result bundle as Markdown.
//
// Usage: coverage-report <path to .xcresult> [base ref] [minimum percent]
// See CoverageReportCore for the report and the exit statuses.
import CoverageReportCore
import Foundation

func printToStandardError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func runReport(arguments: [String]) -> ReportExitStatus {
    let options: ReportOptions
    do {
        options = try parseReportOptions(
            arguments: arguments,
            currentDirectory: URL(
                fileURLWithPath: FileManager.default.currentDirectoryPath,
                isDirectory: true
            )
        )
    } catch {
        printToStandardError(error.description)
        return .usage
    }
    do {
        let dataSource = try XcodeCoverageDataSource.make(resultBundle: options.resultBundle)
        let outcome = try makeReport(options: options, dataSource: dataSource)
        outcome.warnings.forEach(printToStandardError)
        print(outcome.markdown, terminator: "")
        return outcome.exitStatus
    } catch {
        printToStandardError("coverage-report: \(error)")
        return .failure
    }
}

exit(runReport(arguments: Array(CommandLine.arguments.dropFirst())).rawValue)
