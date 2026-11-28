import Foundation

/// A file under one of the file folders that the launcher can open.
struct LocalFile: Hashable {
    /// The folder's own name followed by the path inside the folder, such as
    /// `Downloads/reports/q3.pdf`.
    let name: String
    let url: URL
    /// The search key of `name`. The folders can hold tens of thousands of
    /// files, so the catalog builds the key once, on its background queue,
    /// instead of the launcher on each keystroke.
    let searchKey: SearchKey

    init(name: String, url: URL) {
        self.name = name
        self.url = url
        self.searchKey = SearchKey(name)
    }
}
