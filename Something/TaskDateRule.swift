import Foundation

/// The day that a phrase names.
enum TaskDay: Equatable {
    case daysFromToday(Int)
    /// A weekday as `Calendar` counts it, 1 for Sunday. `weeksAhead` is 0 for
    /// the next one to come, and 1 for the one in the next calendar week.
    case weekday(Int, weeksAhead: Int)
}

/// The meaning of one date phrase.
enum TaskDateValue: Equatable {
    case day(TaskDay)
    case time(ClockTime)
    case minutesFromNow(Int)
}

/// A date phrase that a rule found in a task.
struct TaskDatePhrase {
    /// The place of the phrase, with the particles that belong to it, in UTF-16
    /// units.
    let range: NSRange
    let value: TaskDateValue
    /// Whether the phrase says until when, such as `by friday` or `金曜まで`.
    let isDeadline: Bool
}

/// One form of date phrase: a regular expression, and the meaning of its match.
struct TaskDateRule {
    /// The named groups of one match, by name. A missing group reads as nil.
    typealias Groups = (String) -> String?

    // A pattern cannot use one group name twice.
    private static let deadlineGroups = ["deadline", "deadlineBefore", "untilParticle"]

    private let expression: NSRegularExpression
    private let makeValue: (Groups) -> TaskDateValue?

    private init(_ pattern: String, makeValue: @escaping (Groups) -> TaskDateValue?) {
        do {
            expression = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
        } catch {
            preconditionFailure("The pattern of a date rule is a constant: \(error)")
        }
        self.makeValue = makeValue
    }

    /// Returns the phrases of this form in `text`, whose digits are ASCII.
    func findPhrases(in text: NSString) -> [TaskDatePhrase] {
        let wholeRange = NSRange(location: 0, length: text.length)
        return expression.matches(in: text as String, range: wholeRange).compactMap { match in
            let groups: Groups = { name in
                // Foundation does not say what an undeclared name does.
                guard expression.pattern.contains("(?<\(name)>") else { return nil }
                let range = match.range(withName: name)
                return range.location == NSNotFound ? nil : text.substring(with: range)
            }
            guard let value = makeValue(groups) else { return nil }
            return TaskDatePhrase(
                range: match.range,
                value: value,
                isDeadline: Self.deadlineGroups.contains { groups($0) != nil }
            )
        }
    }
}

extension TaskDateRule {
    static let all = [
        englishDay, englishWeekday, englishOffset, japaneseDay, japaneseWeekday, japaneseOffset,
        clock, japaneseTime,
    ]

    // The words around an English phrase or a clock time. The end rejects a
    // range such as `9:00-10:00` and a possessive such as `today's`.
    private static let start = "(?<![a-z0-9_:/@'’.+〜~–-])"
    private static let preposition = "(?:(?<deadline>by|before|until|till) +|(?:at|on) +)?"
    private static let end = "(?![a-z0-9_:/@'’〜~–-]|\\.[0-9])"
    // The particles after a Japanese phrase. The lookaheads keep the first
    // letters of a word such as にんじん, はがき, or から揚げ.
    private static let particle =
        "(?:(?<untilParticle>まで)に?|(?:頃|ごろ)?(?:に(?!ん)|は(?!が)|から(?!揚))?)"

    private static let clockPattern = "[0-9]{1,2}(?::[0-9]{2} ?(?:am|pm)?| ?(?:am|pm))"

    private static let englishDay = TaskDateRule(
        start + preposition + "(?<day>today|tomorrow|(?:the +)?day +after +tomorrow)" + end,
        makeValue: { groups in
            switch groups("day")?.lowercased() {
            case "today": .day(.daysFromToday(0))
            case "tomorrow": .day(.daysFromToday(1))
            default: .day(.daysFromToday(2))
            }
        }
    )

    // An abbreviation such as `sun` or `wed` is also a word, so it counts only
    // after a word such as `on`, before a time, or at the end of the task.
    private static let englishWeekday = TaskDateRule(
        start + "(?<!every |other |last )"
            + "(?:(?:(?<deadline>by|before|until|till) +|on +)?(?:(?:(?<next>next)|this) +)?"
            + "(?<name>monday|tuesday|wednesday|thursday|friday|saturday|sunday)"
            + "|(?:(?<deadlineBefore>by|before|until|till)|on|this|(?<nextBefore>next)) +"
            + "(?<shortAfter>mon|tues?|wed|thu(?:rs?)?|fri|sat|sun)"
            + "|(?<short>mon|tues?|wed|thu(?:rs?)?|fri|sat|sun)"
            + "(?= *$| +(?:at +)?\(clockPattern)))" + end,
        makeValue: { groups in
            let name = groups("name") ?? groups("shortAfter") ?? groups("short") ?? ""
            let names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
            let isNext = groups("next") != nil || groups("nextBefore") != nil
            return names.firstIndex(of: String(name.lowercased().prefix(3)))
                .map { .day(.weekday($0 + 1, weeksAhead: isNext ? 1 : 0)) }
        }
    )

    private static let englishOffset = TaskDateRule(
        start + "(?:in +(?<count>[0-9]{1,3}) *"
            + "(?<unit>m|mins?|minutes?|h|hrs?|hours?|d|days?|w|weeks?)"
            + "|\\+(?<plusCount>[0-9]{1,3})(?<plusUnit>min|h|d|w))" + end,
        makeValue: { groups in
            guard let count = (groups("count") ?? groups("plusCount")).flatMap({ Int($0) }) else {
                return nil
            }
            switch (groups("unit") ?? groups("plusUnit"))?.lowercased().first {
            case "m": return .minutesFromNow(count)
            case "h": return .minutesFromNow(count * 60)
            case "d": return .day(.daysFromToday(count))
            default: return .day(.daysFromToday(count * 7))
            }
        }
    )

    // しあさって holds あさって, and 明日香 and 今日子 are names.
    private static let japaneseDay = TaskDateRule(
        "(?<day>今日(?!子)(?:中(?=に))?|本日|明日(?!香)|あした|明後日|しあさって|あさって)" + particle,
        makeValue: { groups in
            switch groups("day") {
            case "明日", "あした": .day(.daysFromToday(1))
            case "明後日", "あさって": .day(.daysFromToday(2))
            case "しあさって": .day(.daysFromToday(3))
            default: .day(.daysFromToday(0))
            }
        }
    )

    private static let japaneseWeekday = TaskDateRule(
        "(?<!毎|毎週|毎週の|隔週|隔週の|先週|先週の|[0-9])(?:(?<week>今週|来週|再来週)の?)?"
            + "(?<name>[月火水木金土日])曜日?(?!大工)" + particle,
        makeValue: { groups in
            let weeksAhead = ["来週": 1, "再来週": 2][groups("week") ?? ""] ?? 0
            let names = ["日", "月", "火", "水", "木", "金", "土"]
            return names.firstIndex(of: groups("name") ?? "")
                .map { .day(.weekday($0 + 1, weeksAhead: weeksAhead)) }
        }
    )

    private static let japaneseOffset = TaskDateRule(
        "(?<![0-9.:])(?<count>[0-9]{1,3})(?<unit>分|時間|日|週間)後" + particle,
        makeValue: { groups in
            guard let count = groups("count").flatMap({ Int($0) }) else { return nil }
            switch groups("unit") {
            case "分": return .minutesFromNow(count)
            case "時間": return .minutesFromNow(count * 60)
            case "日": return .day(.daysFromToday(count))
            default: return .day(.daysFromToday(count * 7))
            }
        }
    )

    private static let clock = TaskDateRule(
        start + preposition + "(?<time>\(clockPattern))" + end + particle,
        makeValue: { groups in
            groups("time").flatMap { ClockTime(parsing: $0.lowercased()) }.map { .time($0) }
        }
    )

    private static let japaneseTime = TaskDateRule(
        "(?<![0-9.:〜~–-])(?<half>午前|午後)?(?<hour>[0-9]{1,2})時(?!間)"
            + "(?:(?<thirty>半)|(?<minute>[0-9]{1,2})分)?(?![0-9〜~–-])" + particle,
        makeValue: { groups in
            guard let hour = groups("hour").flatMap({ Int($0) }) else { return nil }
            let minute =
                groups("thirty") != nil ? 30 : groups("minute").flatMap { Int($0) } ?? 0
            guard let half = groups("half") else {
                return ClockTime(hour: hour, minute: minute).map { .time($0) }
            }
            // 午後0時 and 午後12時 both mean noon.
            guard (0...12).contains(hour) else { return nil }
            let hourOfDay = hour % 12 + (half == "午後" ? 12 : 0)
            return ClockTime(hour: hourOfDay, minute: minute).map { .time($0) }
        }
    )
}
