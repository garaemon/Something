import Foundation

/// Narrows applications by a query in the style of Emacs anything.el.
enum ApplicationMatcher {
    /// Returns the applications whose names contain every whitespace-separated
    /// pattern in `query`, ignoring case.
    ///
    /// Names that start with the first pattern come first. Ties are ordered by
    /// name. An empty query returns every application.
    static func filterApplications(
        _ applications: [LaunchableApplication],
        matching query: String
    ) -> [LaunchableApplication] {
        filterItems(applications, matching: query, name: \.name)
    }

    /// Returns the items whose `name` contains every whitespace-separated
    /// pattern in `query`, ordered as `filterApplications` orders applications.
    ///
    /// Builds a `SearchIndex` on each call. A source that narrows the same
    /// long list on every keystroke keeps its own `SearchIndex` instead.
    static func filterItems<Item>(
        _ items: [Item],
        matching query: String,
        name: (Item) -> String
    ) -> [Item] {
        SearchIndex(items, name: name).filter(matching: query)
    }

    /// Returns `items` ordered by name, as Finder orders names, so that
    /// "App 2" comes before "App 10".
    ///
    /// Swift's sort finds runs that are already in order, so sorting a list
    /// sorted by this function again costs only one comparison per item.
    static func sortByName<Item>(_ items: [Item], name: (Item) -> String) -> [Item] {
        items.sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
    }
}
