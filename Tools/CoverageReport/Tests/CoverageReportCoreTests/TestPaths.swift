import CoverageReportCore

/// Returns the repository path of a literal that a test knows to be relative.
func repositoryPath(_ text: String) -> RepositoryPath {
    guard let path = RepositoryPath(text) else {
        preconditionFailure("\(text) is not a relative path")
    }
    return path
}
