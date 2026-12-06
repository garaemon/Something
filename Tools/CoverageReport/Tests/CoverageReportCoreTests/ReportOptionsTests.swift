import CoverageReportCore
import Foundation
import Testing

private let workDirectory = URL(fileURLWithPath: "/work", isDirectory: true)

@Test func should_skip_changed_lines_when_only_result_bundle_is_given() throws {
    let options = try parseReportOptions(
        arguments: ["build/Test.xcresult"],
        currentDirectory: workDirectory
    )

    #expect(options.changedLinesRequest == .skip)
}

@Test func should_resolve_relative_result_bundle_against_current_directory() throws {
    let options = try parseReportOptions(
        arguments: ["build/Test.xcresult"],
        currentDirectory: workDirectory
    )

    #expect(options.resultBundle.path == "/work/build/Test.xcresult")
}

@Test func should_keep_absolute_result_bundle() throws {
    let options = try parseReportOptions(
        arguments: ["/elsewhere/Test.xcresult"],
        currentDirectory: workDirectory
    )

    #expect(options.resultBundle.path == "/elsewhere/Test.xcresult")
}

@Test func should_skip_changed_lines_when_base_ref_and_minimum_are_empty() throws {
    let options = try parseReportOptions(
        arguments: ["build/Test.xcresult", "", ""],
        currentDirectory: workDirectory
    )

    #expect(options.changedLinesRequest == .skip)
}

@Test func should_measure_changed_lines_without_minimum_when_minimum_is_empty() throws {
    let options = try parseReportOptions(
        arguments: ["build/Test.xcresult", "origin/main", ""],
        currentDirectory: workDirectory
    )

    #expect(options.changedLinesRequest == .measure(baseRef: "origin/main", minimum: nil))
}

@Test func should_measure_changed_lines_against_minimum() throws {
    let options = try parseReportOptions(
        arguments: ["build/Test.xcresult", "origin/main", "80"],
        currentDirectory: workDirectory
    )

    #expect(
        options.changedLinesRequest
            == .measure(baseRef: "origin/main", minimum: MinimumPercent(parsing: "80"))
    )
}

@Test func should_reject_no_arguments() {
    #expect(throws: UsageError.wrongArgumentCount) {
        try parseReportOptions(arguments: [], currentDirectory: workDirectory)
    }
}

@Test func should_reject_four_arguments() {
    #expect(throws: UsageError.wrongArgumentCount) {
        try parseReportOptions(arguments: ["a", "b", "80", "d"], currentDirectory: workDirectory)
    }
}

@Test func should_reject_minimum_without_base_ref() {
    #expect(throws: UsageError.minimumWithoutBaseRef) {
        try parseReportOptions(
            arguments: ["build/Test.xcresult", "", "80"],
            currentDirectory: workDirectory
        )
    }
}

@Test func should_reject_minimum_that_is_not_a_percent() {
    #expect(throws: UsageError.invalidMinimumPercent("101")) {
        try parseReportOptions(
            arguments: ["build/Test.xcresult", "origin/main", "101"],
            currentDirectory: workDirectory
        )
    }
}

@Test(arguments: ["0", "9", "10", "99", "100"])
func should_accept_minimum_percent(text: String) {
    #expect(MinimumPercent(parsing: text) != nil)
}

@Test(arguments: ["", "-1", "101", "080", "8.5", "+80", " 80", "abc"])
func should_reject_minimum_percent(text: String) {
    #expect(MinimumPercent(parsing: text) == nil)
}

@Test func should_keep_minimum_percent_value() {
    #expect(MinimumPercent(parsing: "80")?.value == 80)
}
