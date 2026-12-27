import Foundation

/// Reads the date in a task such as `buy milk tomorrow 9am` or
/// `明日9時に牛乳を買う`, and takes the words of the date out of the title.
///
/// The rules cover a few forms in English and Japanese, which one task may mix:
///
/// - Days: `today`, `tomorrow`, `day after tomorrow`, weekday names,
///   `next friday`, `+3d`, `in 2 weeks`, `今日`, `明日`, `明後日`, `金曜`,
///   `来週の金曜`, `3日後`.
/// - Times: `15:00`, `3pm`, `15時`, `9時半`, `午後3時`.
/// - Times from now: `in 2h`, `+2h`, `30分後`, `2時間後`.
///
/// A date that belongs to a noun, such as `today's news` or `明日の会議`, and a
/// repeated one, such as `every friday` or `毎週金曜`, are not the date of the
/// task and stay in the title.
enum TaskDateParser {
    /// Returns the task that `text` describes at the time `now`. The task has
    /// no schedule, and keeps the whole text as its title, when the text holds
    /// no date, or nothing but a date.
    static func parse(_ text: String, now: Date, calendar: Calendar) -> TaskDraft {
        let wholeTitle = text.collapsingWhitespace()
        let undatedDraft = TaskDraft(title: wholeTitle, schedule: nil)
        let phrases = pickPhrases(from: findPhrases(in: wholeTitle))
        guard !phrases.isEmpty,
            let schedule = makeSchedule(of: phrases.map(\.value), now: now, calendar: calendar)
        else { return undatedDraft }
        // SCHEDULED says when the task starts, not when it is due, so the title
        // keeps the words of a deadline, such as `by friday` or `金曜まで`.
        if phrases.contains(where: \.isDeadline) {
            return TaskDraft(title: wholeTitle, schedule: schedule)
        }
        let title = removePhrases(phrases, from: wholeTitle)
        return title.isEmpty ? undatedDraft : TaskDraft(title: title, schedule: schedule)
    }

    // Takes one day and one time, or one time from now, whichever comes first.
    private static func pickPhrases(from phrases: [TaskDatePhrase]) -> [TaskDatePhrase] {
        guard let first = phrases.first else { return [] }
        let second: TaskDatePhrase?
        switch first.value {
        case .minutesFromNow:
            second = nil
        case .day:
            second = phrases.first { if case .time = $0.value { true } else { false } }
        case .time:
            second = phrases.first { if case .day = $0.value { true } else { false } }
        }
        return [first] + (second.map { [$0] } ?? [])
    }

    private static func removePhrases(_ phrases: [TaskDatePhrase], from text: String) -> String {
        let title = NSMutableString(string: text)
        for phrase in phrases.sorted(by: { $0.range.location > $1.range.location }) {
            title.replaceCharacters(in: phrase.range, with: "")
        }
        let separators = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: ",、"))
        return (title as String).collapsingWhitespace().trimmingCharacters(in: separators)
    }
}

// Finding the phrases.
extension TaskDateParser {
    /// Returns the date phrases of `text` in order, without overlaps.
    private static func findPhrases(in text: String) -> [TaskDatePhrase] {
        let foldedText = foldFullWidthCharacters(text) as NSString
        let candidates = TaskDateRule.all
            .flatMap { $0.findPhrases(in: foldedText) }
            .sorted { $0.range.location < $1.range.location }
        var phrases: [TaskDatePhrase] = []
        for candidate in candidates
        where candidate.range.location >= (phrases.last.map { NSMaxRange($0.range) } ?? 0) {
            phrases.append(candidate)
        }
        return dropModifiers(phrases, in: foldedText)
    }

    // A phrase before の belongs to the next noun, such as 明日の会議, unless
    // that noun is another phrase, such as 明日の9時. A dropped phrase takes the
    // phrase right before it along, such as 明日 in 明日9時の会議.
    private static func dropModifiers(
        _ phrases: [TaskDatePhrase],
        in text: NSString
    ) -> [TaskDatePhrase] {
        var keptPhrases: [TaskDatePhrase] = []
        // The start of the phrase after the current one, and whether it was kept.
        var next: (start: Int, isKept: Bool)?
        for phrase in phrases.reversed() {
            let end = NSMaxRange(phrase.range)
            let isBeforeNo = text.substring(from: end).hasPrefix("の")
            let phraseEnd = isBeforeNo ? end + 1 : end
            let isJoinedToNext =
                next.map { next in
                    let gap = NSRange(location: phraseEnd, length: max(0, next.start - phraseEnd))
                    return text.substring(with: gap).allSatisfy(\.isWhitespace)
                } ?? false
            let isKept = isJoinedToNext ? next?.isKept == true : !isBeforeNo
            if isKept {
                let range = NSRange(phrase.range.location..<phraseEnd)
                keptPhrases.append(
                    TaskDatePhrase(range: range, value: phrase.value, isDeadline: phrase.isDeadline)
                )
            }
            next = (phrase.range.location, isKept)
        }
        return keptPhrases.reversed()
    }

    // A Japanese input method types full-width digits and signs, such as
    // `１５：００`. Each one is a single UTF-16 unit like its ASCII form, so the
    // ranges of the folded text fit the original one.
    private static func foldFullWidthCharacters(_ text: String) -> String {
        let foldedUnits = text.utf16.map { unit in
            (0xFF01...0xFF5E).contains(unit) ? unit - 0xFEE0 : unit
        }
        return String(decoding: foldedUnits, as: UTF16.self)
    }
}

// Turning the phrases into a date.
extension TaskDateParser {
    private static func makeSchedule(
        of values: [TaskDateValue],
        now: Date,
        calendar: Calendar
    ) -> TaskSchedule? {
        var day: TaskDay?
        var time: ClockTime?
        for value in values {
            switch value {
            case .minutesFromNow(let minutes):
                return calendar.date(byAdding: .minute, value: minutes, to: now)
                    .map { TaskSchedule(date: $0, hasTime: true) }
            case .day(let value):
                day = value
            case .time(let value):
                time = value
            }
        }
        let isTimeLeftToday =
            time.flatMap { makeDate(dayOffset: 0, time: $0, now: now, calendar: calendar) }
            .map { $0 > now } ?? false
        let dayOffset = makeDayOffset(
            of: day,
            isTimeLeftToday: isTimeLeftToday,
            todayWeekday: calendar.component(.weekday, from: now)
        )
        return makeDate(dayOffset: dayOffset, time: time, now: now, calendar: calendar)
            .map { TaskSchedule(date: $0, hasTime: time != nil) }
    }

    // A time alone and a weekday alone both mean the next one to come.
    private static func makeDayOffset(
        of day: TaskDay?,
        isTimeLeftToday: Bool,
        todayWeekday: Int
    ) -> Int {
        switch day {
        case nil:
            return isTimeLeftToday ? 0 : 1
        case .daysFromToday(let days):
            return days
        case .weekday(let weekday, weeksAhead: 0):
            let offset = (weekday - todayWeekday + 7) % 7
            return offset == 0 && !isTimeLeftToday ? 7 : offset
        case .weekday(let weekday, let weeksAhead):
            // Weeks start on Monday here, so that 来週の日曜 is the Sunday
            // after 来週の土曜.
            let daysSinceMonday = { (weekday: Int) in (weekday + 5) % 7 }
            return weeksAhead * 7 + daysSinceMonday(weekday) - daysSinceMonday(todayWeekday)
        }
    }

    private static func makeDate(
        dayOffset: Int,
        time: ClockTime?,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        guard let day = calendar.date(byAdding: .day, value: dayOffset, to: now) else { return nil }
        var components = calendar.dateComponents([.era, .year, .month, .day], from: day)
        components.hour = time?.hour ?? 0
        components.minute = time?.minute ?? 0
        return calendar.date(from: components)
    }
}
