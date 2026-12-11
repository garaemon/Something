import Foundation

/// A time zone with the label that a result shows for it, such as `JST`.
struct NamedTimeZone: Equatable {
    let label: String
    let timeZone: TimeZone
}

/// One zone of the catalog, by its IANA identifier.
struct TimeZoneDefinition {
    let label: String
    let identifier: String
    /// Lowercase names, such as `pst` or `los angeles`. Each name belongs to one zone.
    let aliases: [String]

    /// The zone, or nil when the system lacks `identifier`.
    var zone: NamedTimeZone? {
        TimeZone(identifier: identifier).map { NamedTimeZone(label: label, timeZone: $0) }
    }
}

/// The time zones that the launcher converts between, by the names that the
/// user may type for them.
enum TimeZoneCatalog {
    // A zone with daylight saving time takes both of its abbreviations, and
    // its label names neither, so that `pst` in July reads as PDT. `cst` is
    // US Central Time; China Standard Time goes by the names of its cities.
    static let definitions: [TimeZoneDefinition] = [
        define("UTC", "UTC", "utc"),
        define("GMT", "GMT", "gmt"),
        define("JST", "Asia/Tokyo", "jst", "tokyo", "japan"),
        define("KST", "Asia/Seoul", "kst", "seoul", "korea"),
        define("China", "Asia/Shanghai", "china", "beijing", "shanghai"),
        define("HKT", "Asia/Hong_Kong", "hkt", "hong kong"),
        define("SGT", "Asia/Singapore", "sgt", "singapore"),
        define("IST", "Asia/Kolkata", "ist", "india", "delhi", "mumbai"),
        define("Central Europe", "Europe/Berlin", "cet", "cest", "berlin", "paris", "amsterdam"),
        define("London", "Europe/London", "bst", "london", "uk"),
        define("ET", "America/New_York", "est", "edt", "new york", "nyc", "boston"),
        define("CT", "America/Chicago", "cst", "cdt", "chicago"),
        define("MT", "America/Denver", "mst", "mdt", "denver"),
        define(
            "PT",
            "America/Los_Angeles",
            "pst",
            "pdt",
            "los angeles",
            "san francisco",
            "seattle"
        ),
        define("HST", "Pacific/Honolulu", "hst", "hawaii", "honolulu"),
        define("Sydney", "Australia/Sydney", "aest", "aedt", "sydney"),
    ]

    private static let zonesByAlias: [String: NamedTimeZone] = {
        var table: [String: NamedTimeZone] = [:]
        for definition in definitions {
            guard let zone = definition.zone else { continue }
            for alias in definition.aliases {
                table[alias] = zone
            }
        }
        return table
    }()

    /// Returns the label of the zone with `identifier`, such as `JST` for
    /// `Asia/Tokyo`, or nil when the catalog lacks that zone. A city of the
    /// identifier that the catalog lists as an alias also counts, so that
    /// `Europe/Paris` gets the label of `paris`.
    static func findLabel(forIdentifier identifier: String) -> String? {
        if let definition = definitions.first(where: { $0.identifier == identifier }) {
            return definition.label
        }
        let cityName = identifier.split(separator: "/").last.map {
            $0.replacingOccurrences(of: "_", with: " ").lowercased()
        }
        return cityName.flatMap { zonesByAlias[$0]?.label }
    }

    /// Returns the time zone that `name` stands for, or nil when no zone has
    /// that name. `name` is lowercase, with words separated by single spaces.
    static func findTimeZone(named name: String) -> NamedTimeZone? {
        zonesByAlias[name]
    }

    private static func define(
        _ label: String,
        _ identifier: String,
        _ aliases: String...
    ) -> TimeZoneDefinition {
        TimeZoneDefinition(label: label, identifier: identifier, aliases: aliases)
    }
}
