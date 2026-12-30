import XCTest

@testable import Something

final class TaskDateParserTests: XCTestCase {
    // 2026-11-17 21:04 in Tokyo, a Tuesday.
    private let now = Date(timeIntervalSince1970: 1_794_917_040)

    private var tokyoCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    /// Writes the parsed task as `<title>|<yyyy-MM-dd>[ <HH:mm>]`, or as the
    /// title alone without a schedule.
    private func describe(_ text: String) -> String {
        let draft = TaskDateParser.parse(text, now: now, calendar: tokyoCalendar)
        guard let schedule = draft.schedule else { return draft.title }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = tokyoCalendar.timeZone
        formatter.dateFormat = schedule.hasTime ? "yyyy-MM-dd HH:mm" : "yyyy-MM-dd"
        return "\(draft.title)|\(formatter.string(from: schedule.date))"
    }

    private func assertParses(
        _ expectations: KeyValuePairs<String, String>,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for (text, expected) in expectations {
            XCTAssertEqual(describe(text), expected, "for \(text)", file: file, line: line)
        }
    }

    func test_should_parse_english_days() {
        assertParses([
            "buy milk today": "buy milk|2026-11-17",
            "Tomorrow buy milk": "buy milk|2026-11-18",
            "call bob the day after tomorrow": "call bob|2026-11-19",
            "call bob tomorrow about rent": "call bob about rent|2026-11-18",
            "buy milk +3d": "buy milk|2026-11-20",
            "buy milk in 2 weeks": "buy milk|2026-12-01",
        ])
    }

    func test_should_parse_english_weekdays_as_next_one_to_come() {
        assertParses([
            "buy milk friday": "buy milk|2026-11-20",
            "buy milk on Monday": "buy milk|2026-11-23",
            // Today is Tuesday.
            "buy milk tuesday": "buy milk|2026-11-24",
            "buy milk tuesday 23:00": "buy milk|2026-11-17 23:00",
            "buy milk tuesday 9:00": "buy milk|2026-11-24 09:00",
            "buy milk next friday": "buy milk|2026-11-27",
            "buy milk next sun": "buy milk|2026-11-29",
        ])
    }

    func test_should_parse_weekday_abbreviation_only_where_it_reads_as_day() {
        assertParses([
            "buy milk fri": "buy milk|2026-11-20",
            "sat 10:00 buy milk": "buy milk|2026-11-21 10:00",
            "on wed buy milk": "buy milk|2026-11-18",
            "buy sun cream": "buy sun cream",
        ])
    }

    func test_should_parse_times() {
        assertParses([
            "buy milk tomorrow 9am": "buy milk|2026-11-18 09:00",
            "buy milk tomorrow at 9:30 pm": "buy milk|2026-11-18 21:30",
            "tomorrow standup 10:00": "standup|2026-11-18 10:00",
            "15:00 friday standup": "standup|2026-11-20 15:00",
            // A time alone is the next one to come.
            "buy milk 23:00": "buy milk|2026-11-17 23:00",
            "buy milk 3pm": "buy milk|2026-11-18 15:00",
        ])
    }

    func test_should_parse_times_from_now() {
        assertParses([
            "check oven in 30 min": "check oven|2026-11-17 21:34",
            "check oven in 2h": "check oven|2026-11-17 23:04",
            "check oven +4h": "check oven|2026-11-18 01:04",
            "30分後にオーブンを見る": "オーブンを見る|2026-11-17 21:34",
            "オーブン 2時間後": "オーブン|2026-11-17 23:04",
        ])
    }

    func test_should_parse_japanese_days() {
        assertParses([
            "今日中に牛乳を買う": "牛乳を買う|2026-11-17",
            "今日中国語を勉強": "中国語を勉強|2026-11-17",
            "明日牛乳を買う": "牛乳を買う|2026-11-18",
            "明日にんじんを買う": "にんじんを買う|2026-11-18",
            "牛乳を明後日買う": "牛乳を買う|2026-11-19",
            "しあさって 牛乳": "牛乳|2026-11-20",
            "3日後 牛乳": "牛乳|2026-11-20",
            "1週間後に牛乳": "牛乳|2026-11-24",
        ])
    }

    func test_should_parse_japanese_weekdays() {
        assertParses([
            "金曜に牛乳": "牛乳|2026-11-20",
            "月曜日 牛乳": "牛乳|2026-11-23",
            "来週の金曜 牛乳": "牛乳|2026-11-27",
            "来週日曜日は歯医者": "歯医者|2026-11-29",
            "再来週の月曜 牛乳": "牛乳|2026-11-30",
        ])
    }

    func test_should_parse_japanese_times() {
        assertParses([
            "明日9時に牛乳を買う": "牛乳を買う|2026-11-18 09:00",
            "牛乳を明日の午後3時半に買う": "牛乳を買う|2026-11-18 15:30",
            "明日 15時20分 会議": "会議|2026-11-18 15:20",
            "明日１５：００から会議": "会議|2026-11-18 15:00",
            "午後0時 昼食": "昼食|2026-11-18 12:00",
        ])
    }

    func test_should_parse_mixed_languages() {
        assertParses([
            "buy milk 明日 9am": "buy milk|2026-11-18 09:00",
            "tomorrow 15時 会議": "会議|2026-11-18 15:00",
            "明日buy milk": "buy milk|2026-11-18",
        ])
    }

    func test_should_keep_deadline_words_in_title() {
        assertParses([
            "send report by friday": "send report by friday|2026-11-20",
            "金曜までに レポート": "金曜までに レポート|2026-11-20",
        ])
    }

    func test_should_ignore_date_that_belongs_to_noun() {
        assertParses([
            "read today's news": "read today's news",
            "明日の会議の準備": "明日の会議の準備",
            "明日9時の会議の準備": "明日9時の会議の準備",
        ])
    }

    func test_should_ignore_repeated_and_past_weekdays() {
        assertParses([
            "clean every friday": "clean every friday",
            "report last monday": "report last monday",
            "毎週月曜 掃除": "毎週月曜 掃除",
            "先週の月曜 報告": "先週の月曜 報告",
        ])
    }

    func test_should_ignore_text_that_only_looks_like_date() {
        assertParses([
            "buy 3 apples": "buy 3 apples",
            "book 9:00-10:00": "book 9:00-10:00",
            "meet at 25:00": "meet at 25:00",
            "99時 牛乳": "99時 牛乳",
            "午後15時 牛乳": "午後15時 牛乳",
            "2時間勉強する": "2時間勉強する",
            "明日香に電話": "明日香に電話",
            "日曜大工": "日曜大工",
        ])
    }

    func test_should_keep_text_that_is_only_date_as_title() {
        assertParses(["tomorrow 9am": "tomorrow 9am", "明日": "明日"])
    }

    func test_should_label_schedule_relative_to_now() {
        let labels = ["today 23:00", "tomorrow", "friday", "in 20 weeks"].map { dateText in
            TaskDateParser.parse("x \(dateText)", now: now, calendar: tokyoCalendar)
                .schedule?.makeLabel(now: now, calendar: tokyoCalendar)
        }

        XCTAssertEqual(
            labels, ["today 23:00", "tomorrow", "Fri, Nov 20", "Tue, Apr 6, 2027"])
    }
}
