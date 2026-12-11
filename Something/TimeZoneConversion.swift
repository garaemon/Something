import Foundation

/// A time of day on a 24-hour clock.
struct ClockTime: Equatable {
    /// 0 through 23.
    let hour: Int
    /// 0 through 59.
    let minute: Int

    /// Returns the time, or nil when `hour` or `minute` is out of range.
    init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// Returns the time that lowercase `text` spells, such as `5pm`, `5:30 pm`,
    /// `17:30`, `noon`, or `midnight`, or nil for any other text.
    init?(parsing text: String) {
        switch text {
        case "noon":
            self.init(hour: 12, minute: 0)
        case "midnight":
            self.init(hour: 0, minute: 0)
        default:
            guard
                let match = text.wholeMatch(
                    of: /([0-9]{1,2})(?::([0-9]{2}))? ?(am|pm)?/
                ),
                let hour = Int(match.1),
                let minute = match.2.map({ Int($0) }) ?? 0,
                let hourOfDay = Self.convertToHourOfDay(hour, meridiem: match.3)
            else { return nil }
            self.init(hour: hourOfDay, minute: minute)
        }
    }

    private static func convertToHourOfDay(_ hour: Int, meridiem: Substring?) -> Int? {
        switch meridiem {
        case nil:
            return hour
        case .some(let meridiem):
            guard (1...12).contains(hour) else { return nil }
            return hour % 12 + (meridiem == "pm" ? 12 : 0)
        }
    }
}

/// The converted time of a query such as `5pm pst in jst`.
struct TimeZoneConversionResult: Equatable {
    /// The time in the target zone on a 24-hour clock, such as `10:00`.
    let timeText: String
    let zoneLabel: String
    /// The day in the target zone, such as `Fri, Dec 11`.
    let dayText: String

    /// The text that the result row shows and that a pick copies.
    var resultText: String { "\(timeText) \(zoneLabel) (\(dayText))" }
}

/// Converts queries of the form `<time> [<zone>] (in|to|as) <zone>`, such as
/// `5pm pst in jst`, `now in utc`, or `9:30 in london`. A query without a
/// source zone reads the time in the local zone.
enum TimeZoneConversion {
    private enum SourceTime {
        case now
        case clock(ClockTime)
    }

    /// Returns the conversion that `query` asks for on the day of `now` in the
    /// source zone, or nil when `query` is not of that form.
    static func convert(
        _ query: String,
        now: Date,
        localTimeZone: TimeZone
    ) -> TimeZoneConversionResult? {
        // A label that names the zone keeps a copied result readable on a
        // machine in another zone. The system abbreviation is mostly an
        // offset such as `GMT+1`, so the catalog label comes first.
        let localZone = NamedTimeZone(
            label: TimeZoneCatalog.findLabel(forIdentifier: localTimeZone.identifier)
                ?? localTimeZone.abbreviation(for: now) ?? localTimeZone.identifier,
            timeZone: localTimeZone
        )
        return ConversionQuery.makeReadings(of: query).lazy
            .compactMap { reading -> TimeZoneConversionResult? in
                guard let target = findZone(named: reading.targetUnitName, localZone: localZone),
                    let instant = findInstant(
                        of: reading.sourceText,
                        now: now,
                        localZone: localZone
                    )
                else { return nil }
                return makeResult(instant, in: target)
            }
            .first
    }

    private static func findZone(named name: String, localZone: NamedTimeZone) -> NamedTimeZone? {
        name == "local" ? localZone : TimeZoneCatalog.findTimeZone(named: name)
    }

    // The zone may span several words, such as `new york`, and so may the
    // time, such as `5 pm`, so every split between the two is tried.
    private static func findInstant(
        of sourceText: String,
        now: Date,
        localZone: NamedTimeZone
    ) -> Date? {
        let words = sourceText.split(separator: " ").map(String.init)
        for timeWordCount in stride(from: words.count, through: 1, by: -1) {
            let timeText = words[..<timeWordCount].joined(separator: " ")
            let zoneName = words[timeWordCount...].joined(separator: " ")
            let zone =
                zoneName.isEmpty ? localZone : findZone(named: zoneName, localZone: localZone)
            guard let zone, let time = parseSourceTime(timeText) else { continue }
            return makeInstant(time, in: zone.timeZone, now: now)
        }
        return nil
    }

    private static func parseSourceTime(_ text: String) -> SourceTime? {
        text == "now" ? .now : ClockTime(parsing: text).map(SourceTime.clock)
    }

    private static func makeInstant(_ time: SourceTime, in timeZone: TimeZone, now: Date) -> Date? {
        switch time {
        case .now:
            return now
        case .clock(let clockTime):
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            // date(bySettingHour:) rounds a time that the start of daylight
            // saving time skips, such as 2:30, to 3:00. Components keep the
            // minutes and land on 3:30. A time that the end of daylight saving
            // time repeats, such as 1:30, reads as its first, daylight one.
            var components = calendar.dateComponents([.year, .month, .day], from: now)
            components.hour = clockTime.hour
            components.minute = clockTime.minute
            return calendar.date(from: components)
        }
    }

    private static func makeResult(
        _ instant: Date,
        in zone: NamedTimeZone
    ) -> TimeZoneConversionResult {
        TimeZoneConversionResult(
            timeText: makeFormatter("HH:mm", in: zone.timeZone).string(from: instant),
            zoneLabel: zone.label,
            dayText: makeFormatter("EEE, MMM d", in: zone.timeZone).string(from: instant)
        )
    }

    private static func makeFormatter(_ format: String, in timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }
}
