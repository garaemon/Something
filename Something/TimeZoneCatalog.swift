import Foundation

/// A time zone with the label that a result shows for it, such as `JST`.
struct NamedTimeZone: Equatable {
    let label: String
    let timeZone: TimeZone
}

/// Hand-picked names of one zone, such as abbreviations and countries, which the
/// system database lacks, with the label that a result shows for them.
struct ManualTimeZoneAlias {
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
/// user may type for them: the abbreviations and names of `manualAliases`, then
/// the city and the identifier of every zone of the system, such as
/// `sao paulo` or `america/sao_paulo`.
enum TimeZoneCatalog {
    // A zone with daylight saving time takes both of its abbreviations, and
    // its label names neither, so that `pst` in July reads as PDT. `cst` is
    // US Central Time; China Standard Time goes by the names of its cities.
    static let manualAliases: [ManualTimeZoneAlias] = [
        define("UTC", "UTC", "utc"),
        define("GMT", "GMT", "gmt"),
        define("JST", "Asia/Tokyo", "jst", "tokyo", "japan"),
        define("KST", "Asia/Seoul", "kst", "seoul", "korea"),
        define("China", "Asia/Shanghai", "china", "beijing", "shanghai"),
        define("HKT", "Asia/Hong_Kong", "hkt", "hong kong"),
        define("SGT", "Asia/Singapore", "sgt", "singapore"),
        define("IST", "Asia/Kolkata", "ist", "india", "delhi", "mumbai", "kolkata"),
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
        define("Alaska", "America/Anchorage", "akst", "akdt", "alaska"),
        define("Atlantic", "America/Halifax", "ast", "adt"),
        define("Newfoundland", "America/St_Johns", "nst", "ndt", "newfoundland"),
        define("BRT", "America/Sao_Paulo", "brt", "brazil"),
        define("ART", "America/Argentina/Buenos_Aires", "art", "argentina"),
        define("Western Europe", "Europe/Lisbon", "wet", "west", "portugal"),
        define("Eastern Europe", "Europe/Athens", "eet", "eest"),
        define("MSK", "Europe/Moscow", "msk", "russia"),
        define("GST", "Asia/Dubai", "gst", "uae"),
        define("PKT", "Asia/Karachi", "pkt", "pakistan"),
        define("ICT", "Asia/Bangkok", "ict", "thailand", "vietnam"),
        define("WIB", "Asia/Jakarta", "wib", "indonesia"),
        define("PHT", "Asia/Manila", "pht", "philippines"),
        define("AWST", "Australia/Perth", "awst"),
        define("Adelaide", "Australia/Adelaide", "acst", "acdt"),
        define("Sydney", "Australia/Sydney", "aest", "aedt", "sydney", "melbourne"),
        define("New Zealand", "Pacific/Auckland", "nzst", "nzdt", "new zealand"),
        define("SAST", "Africa/Johannesburg", "sast", "south africa"),
        define("EAT", "Africa/Nairobi", "eat", "kenya"),
        define("WAT", "Africa/Lagos", "wat", "nigeria"),
    ]

    private static let zonesByManualAlias: [String: NamedTimeZone] = {
        var table: [String: NamedTimeZone] = [:]
        for manualAlias in manualAliases {
            guard let zone = manualAlias.zone else { continue }
            for alias in manualAlias.aliases {
                table[alias] = zone
            }
        }
        return table
    }()

    // The city keeps its first zone when two identifiers share it, such as
    // America/Indiana/Indianapolis and the older America/Indianapolis.
    private static let systemZonesByName: [String: NamedTimeZone] = {
        var table: [String: NamedTimeZone] = [:]
        for identifier in TimeZone.knownTimeZoneIdentifiers {
            guard let timeZone = TimeZone(identifier: identifier) else { continue }
            let zone = NamedTimeZone(label: makeCityLabel(identifier), timeZone: timeZone)
            table[identifier.lowercased()] = zone
            let cityName = zone.label.lowercased()
            if table[cityName] == nil {
                table[cityName] = zone
            }
        }
        return table
    }()

    /// Returns the label of the zone with `identifier`, such as `JST` for
    /// `Asia/Tokyo`, or nil when the system lacks that zone. A city of the
    /// identifier that `manualAliases` lists counts as that zone, so that
    /// `Europe/Paris` gets the label of `paris`. Any other zone gets its city,
    /// such as `Bangkok`.
    static func findLabel(forIdentifier identifier: String) -> String? {
        if let manualAlias = manualAliases.first(where: { $0.identifier == identifier }) {
            return manualAlias.label
        }
        guard TimeZone(identifier: identifier) != nil else { return nil }
        let cityLabel = makeCityLabel(identifier)
        return zonesByManualAlias[cityLabel.lowercased()]?.label ?? cityLabel
    }

    /// Returns the time zone that `name` stands for, or nil when no zone has
    /// that name. `name` is lowercase, with words separated by single spaces.
    static func findTimeZone(named name: String) -> NamedTimeZone? {
        zonesByManualAlias[name] ?? systemZonesByName[name]
    }

    // `America/Sao_Paulo` becomes `Sao Paulo`.
    private static func makeCityLabel(_ identifier: String) -> String {
        let city = identifier.split(separator: "/").last.map(String.init) ?? identifier
        return city.replacingOccurrences(of: "_", with: " ")
    }

    private static func define(
        _ label: String,
        _ identifier: String,
        _ aliases: String...
    ) -> ManualTimeZoneAlias {
        ManualTimeZoneAlias(label: label, identifier: identifier, aliases: aliases)
    }
}
