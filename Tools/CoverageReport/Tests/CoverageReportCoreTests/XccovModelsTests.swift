import CoverageReportCore
import Foundation
import Testing

@Test func should_parse_targets_and_files_of_report() throws {
    let json = Data(
        """
        {"coveredLines":3,"executableLines":4,"lineCoverage":0.75,"targets":[
          {"name":"Something.app","coveredLines":3,"executableLines":4,"lineCoverage":0.75,
           "buildProductPath":"/tmp/Something","files":[
             {"name":"A.swift","path":"/r/A.swift","coveredLines":3,"executableLines":4,
              "lineCoverage":0.75,"functions":[]}]}]}
        """.utf8
    )

    let summary = try parseCoverageSummary(json: json)

    #expect(
        summary
            == CoverageSummary(targets: [
                TargetCoverage(
                    name: "Something.app",
                    lineCoverage: 0.75,
                    coveredLines: 3,
                    executableLines: 4,
                    files: [
                        FileCoverage(
                            name: "A.swift",
                            lineCoverage: 0.75,
                            coveredLines: 3,
                            executableLines: 4
                        )
                    ]
                )
            ])
    )
}

@Test func should_parse_lines_with_and_without_execution_count() throws {
    let json = Data(
        """
        {"/r/Something/A.swift":[
          {"isExecutable":false,"line":1},
          {"executionCount":0,"isExecutable":true,"line":2,
           "subranges":[{"column":3,"executionCount":1,"length":2}]}]}
        """.utf8
    )

    let lines = try parseLineCoverage(json: json)

    #expect(
        lines == [
            LineCoverage(line: 1, isExecutable: false, executionCount: nil),
            LineCoverage(line: 2, isExecutable: true, executionCount: 0),
        ]
    )
}

@Test func should_reject_report_without_targets() {
    #expect(throws: DecodingError.self) {
        try parseCoverageSummary(json: Data("{}".utf8))
    }
}
