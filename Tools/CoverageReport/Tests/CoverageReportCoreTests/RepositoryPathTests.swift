import CoverageReportCore
import Foundation
import System
import Testing

@Test func should_keep_relative_path() {
    #expect(RepositoryPath("Something/A.swift")?.description == "Something/A.swift")
}

@Test func should_reject_absolute_path() {
    #expect(RepositoryPath("/repo/Something/A.swift") == nil)
}

@Test func should_reject_empty_path() {
    #expect(RepositoryPath("") == nil)
}

@Test func should_relativize_path_under_repository_root() {
    let path = RepositoryPath(
        relativizing: FilePath("/repo/Something/Sub/B.swift"),
        from: FilePath("/repo")
    )

    #expect(path == RepositoryPath("Something/Sub/B.swift"))
}

@Test func should_not_relativize_path_that_only_shares_name_prefix() {
    let path = RepositoryPath(
        relativizing: FilePath("/repository/Something/A.swift"),
        from: FilePath("/repo")
    )

    #expect(path == nil)
}

@Test func should_not_relativize_root_itself() {
    #expect(RepositoryPath(relativizing: FilePath("/repo"), from: FilePath("/repo")) == nil)
}

@Test func should_tell_file_extension() {
    #expect(RepositoryPath("Something/A.swift")?.hasExtension("swift") == true)
}

@Test func should_not_take_header_for_swift_file() {
    #expect(RepositoryPath("Something/Bridging-Header.h")?.hasExtension("swift") == false)
}

@Test func should_make_absolute_url_inside_repository_root() {
    let url = RepositoryPath("Something/A.swift")?.absoluteURL(
        in: URL(fileURLWithPath: "/repo", isDirectory: true)
    )

    #expect(url?.path == "/repo/Something/A.swift")
}

@Test func should_order_paths_by_code_point() throws {
    let paths = try ["Something/b.swift", "Something/B.swift", "Something/a.swift"].map {
        try #require(RepositoryPath($0))
    }

    #expect(
        paths.sorted().map(\.description)
            == ["Something/B.swift", "Something/a.swift", "Something/b.swift"]
    )
}
