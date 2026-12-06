import CoverageReportCore
import Testing

@Test func should_list_lines_of_hunk_with_count() {
    let diff = """
        diff --git a/Something/A.swift b/Something/A.swift
        index 1111111..2222222 100644
        --- a/Something/A.swift
        +++ b/Something/A.swift
        @@ -10,0 +11,3 @@ struct A {
        +    let first = 1
        +    let second = 2
        +    let third = 3
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(
        changedFiles == [
            ChangedFile(path: repositoryPath("Something/A.swift"), lines: [11, 12, 13])
        ]
    )
}

@Test func should_read_hunk_without_count_as_one_line() {
    let diff = """
        --- a/Something/A.swift
        +++ b/Something/A.swift
        @@ -4 +4 @@ struct A {
        -    let old = 1
        +    let new = 1
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [4])])
}

@Test func should_read_hunk_after_lines_with_carriage_returns() {
    let diff =
        "--- a/Something/A.swift\n+++ b/Something/A.swift\n"
        + "@@ -1,0 +2,2 @@\n+first\r\n+second\r\n"
        + "@@ -8,0 +11 @@\n+third\r\n"

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2, 3, 11])]
    )
}

@Test func should_skip_no_newline_marker_inside_hunk() {
    let diff = """
        --- a/Something/A.swift
        +++ b/Something/A.swift
        @@ -1 +1,2 @@
        -first
        \\ No newline at end of file
        +first
        +second
        --- a/Something/B.swift
        +++ b/Something/B.swift
        @@ -1,0 +2 @@
        +g
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(
        changedFiles == [
            ChangedFile(path: repositoryPath("Something/A.swift"), lines: [1, 2]),
            ChangedFile(path: repositoryPath("Something/B.swift"), lines: [2]),
        ]
    )
}

@Test func should_leave_out_file_whose_hunks_only_delete() {
    let diff = """
        --- a/Something/A.swift
        +++ b/Something/A.swift
        @@ -4,2 +3,0 @@ struct A {
        -    let old = 1
        -    let older = 2
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(changedFiles.isEmpty)
}

@Test func should_read_new_file_from_dev_null() {
    let diff = """
        diff --git a/Something/New.swift b/Something/New.swift
        new file mode 100644
        --- /dev/null
        +++ b/Something/New.swift
        @@ -0,0 +1,2 @@
        +import Foundation
        +let value = 1
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/New.swift"), lines: [1, 2])]
    )
}

@Test func should_not_read_added_line_that_looks_like_hunk_header() {
    let diff = """
        --- a/Something/A.swift
        +++ b/Something/A.swift
        @@ -1,0 +2,1 @@
        +@@ -5 +5 @@
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(changedFiles == [ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2])])
}

@Test func should_sort_files_by_path() {
    let diff = """
        --- a/Something/B.swift
        +++ b/Something/B.swift
        @@ -1,0 +2 @@
        +b
        --- a/Something/A.swift
        +++ b/Something/A.swift
        @@ -1,0 +7 @@
        +a
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(changedFiles.map(\.path.description) == ["Something/A.swift", "Something/B.swift"])
}

@Test func should_merge_hunks_of_one_file_in_order() {
    let diff = """
        --- a/Something/A.swift
        +++ b/Something/A.swift
        @@ -1,0 +2 @@
        +a
        @@ -8,0 +10,2 @@
        +b
        +c
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(
        changedFiles == [
            ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2, 10, 11])
        ]
    )
}

@Test func should_return_nothing_for_empty_diff() {
    #expect(parseChangedFiles(unifiedDiff: "").isEmpty)
}

@Test func should_strip_tab_that_git_appends_to_path_with_space() {
    let diff = """
        --- a/Something/My File.swift\t
        +++ b/Something/My File.swift\t
        @@ -1,0 +2 @@
        +a
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(
        changedFiles == [ChangedFile(path: repositoryPath("Something/My File.swift"), lines: [2])]
    )
}

@Test func should_count_only_added_lines_of_hunk_with_context() {
    let diff = """
        --- a/Something/A.swift
        +++ b/Something/A.swift
        @@ -2,5 +2,5 @@
        -b
        +B
         c
         d
         e
        -f
        +F
        --- a/Something/B.swift
        +++ b/Something/B.swift
        @@ -1,0 +2 @@
        +g
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(
        changedFiles == [
            ChangedFile(path: repositoryPath("Something/A.swift"), lines: [2, 6]),
            ChangedFile(path: repositoryPath("Something/B.swift"), lines: [2]),
        ]
    )
}

@Test func should_unquote_path_that_git_quotes() {
    let diff = """
        --- "a/Something/Say \\"Hi\\"\\\\\\303\\251.swift"
        +++ "b/Something/Say \\"Hi\\"\\\\\\303\\251.swift"
        @@ -1,0 +2 @@
        +a
        """

    let changedFiles = parseChangedFiles(unifiedDiff: diff)

    #expect(changedFiles.map(\.path.description) == ["Something/Say \"Hi\"\\\u{E9}.swift"])
}
