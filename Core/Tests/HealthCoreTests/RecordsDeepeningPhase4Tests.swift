import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase4Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12,
                      _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day,
                                           hour: hour, minute: minute))!
    }

    private func entry(_ month: Int, _ day: Int, _ hour: Int = 12,
                       _ category: JournalEntry.Category,
                       minute: Int = 0,
                       title: String = "记录", detail: String = "") -> JournalEntry {
        JournalEntry(timestamp: date(month, day, hour, minute), category: category,
                     title: title, detail: detail)
    }

    // MARK: 症状时段规律（now = 2026-12-18 周五 12 时，90 天窗自 9 月 20 日起）

    func testSymptomTimePatternEveningMain() {
        // 12 月 1–8 日共 8 条：晚上 6 条（19:30/20:00×3/20:30/21:00）、
        // 上午 2 条；工作日 6 条（1–4、7、8 日）、周末 2 条（5、6 日）；
        // 用药/笔记不进统计，未来与窗外各排除 1 条。
        let entries = [
            entry(12, 1, 20, .symptom), entry(12, 2, 20, .symptom, minute: 30),
            entry(12, 3, 21, .symptom), entry(12, 4, 19, .symptom, minute: 30),
            entry(12, 5, 20, .symptom), entry(12, 6, 9, .symptom),
            entry(12, 7, 20, .symptom), entry(12, 8, 8, .symptom),
            entry(12, 2, 20, .medication), entry(12, 4, 20, .note),
            entry(9, 1, 20, .symptom), entry(12, 25, 20, .symptom)
        ]
        let result = RecordsDeepeningPhase4.symptomTimePattern(
            entries: entries, now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.totalCount, 8)
        XCTAssertEqual(result.recordedDays, 8)
        XCTAssertEqual(result.periodCounts, [0, 2, 0, 6])
        XCTAssertEqual(result.mainPeriodName, "晚上")
        XCTAssertEqual(result.mainPeriodShare ?? 0, 0.75, accuracy: 0.0001)
        // 晚上分钟数 1170/1200/1200/1200/1230/1260，中位数 1200 = 20:00。
        XCTAssertEqual(result.typicalMinutesInMainPeriod ?? 0, 1200, accuracy: 0.0001)
        XCTAssertEqual(result.weekdayCount, 6)
        XCTAssertEqual(result.weekendCount, 2)
        XCTAssertEqual(result.daysSinceLastRecord, 10)
        XCTAssertEqual(result.olderExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.detailLine.contains("多记在晚上（占 75%）"))
        XCTAssertTrue(result.detailLine.contains("典型记录时刻约 20:00"))
        XCTAssertTrue(result.detailLine.contains("不等于症状发生或加重的时刻"))
    }

    func testSymptomTimePatternScatteredPeriods() {
        // 12 月 1–6 日四时段分布 1/2/2/1，主时段并列取较早上午；
        // 主时段只有 2 条，不给典型时刻；工作日 4 条、周末 2 条。
        let entries = [
            entry(12, 1, 2, .symptom), entry(12, 2, 8, .symptom),
            entry(12, 3, 14, .symptom), entry(12, 4, 20, .symptom),
            entry(12, 5, 8, .symptom), entry(12, 6, 14, .symptom)
        ]
        let result = RecordsDeepeningPhase4.symptomTimePattern(
            entries: entries, now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.periodCounts, [1, 2, 2, 1])
        XCTAssertEqual(result.mainPeriodName, "上午")
        XCTAssertNil(result.typicalMinutesInMainPeriod)
        XCTAssertEqual(result.weekdayCount, 4)
        XCTAssertEqual(result.weekendCount, 2)
        XCTAssertTrue(result.detailLine.contains("记录时段较分散"))
    }

    func testSymptomTimePatternEmptyAndTooFew() {
        let empty = RecordsDeepeningPhase4.symptomTimePattern(
            entries: [entry(12, 3, 20, .medication)], now: date(12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.mainPeriodName)
        XCTAssertNil(empty.typicalMinutesInMainPeriod)
        XCTAssertNil(empty.daysSinceLastRecord)
        XCTAssertTrue(empty.detailLine.contains("没记不等于没有症状"))

        // 只有 2 条：不判断时段规律，主时段不足 3 条不给典型时刻。
        let few = RecordsDeepeningPhase4.symptomTimePattern(
            entries: [entry(12, 16, 20, .symptom), entry(12, 18, 8, .symptom)],
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(few.totalCount, 2)
        XCTAssertNil(few.typicalMinutesInMainPeriod)
        XCTAssertEqual(few.daysSinceLastRecord, 0)
        XCTAssertTrue(few.detailLine.contains("先不判断时段规律"))
    }

    // MARK: 日志字数周历（now = 2026-12-18 周五，本周自 12 月 14 日周一起）

    func testJournalLengthCalendarDoubles() {
        // 再前 4 完整周（10/19、10/26、11/2、11/9）各 1 条 50 字，
        // 类别轮换症状/用药/笔记都算；近 4 完整周各 1 条 100 字；
        // 本周 12/15 一条 10 字、12/16 一条标题加详情去空白 4 字；
        // 未来日志排除 1 条。
        func log(_ month: Int, _ day: Int, _ category: JournalEntry.Category,
                 _ characters: Int) -> JournalEntry {
            entry(month, day, 12, category, title: "",
                  detail: String(repeating: "字", count: characters))
        }
        let entries = [
            log(10, 19, .symptom, 50), log(10, 26, .medication, 50),
            log(11, 2, .note, 50), log(11, 9, .symptom, 50),
            log(11, 16, .note, 100), log(11, 23, .symptom, 100),
            log(11, 30, .medication, 100), log(12, 7, .note, 100),
            log(12, 15, .symptom, 10),
            entry(12, 16, 12, .note, title: "a b", detail: "字 字"),
            log(12, 25, .note, 999)
        ]
        let result = RecordsDeepeningPhase4.journalLengthCalendar(
            entries: entries, now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.completeWeeks.count, 8)
        XCTAssertEqual(result.completeWeeks.first?.entryCount, 1)
        XCTAssertEqual(result.completeWeeks.first?.totalCharacters, 50)
        XCTAssertEqual(result.completeWeeks.last?.medianCharacters ?? 0, 100,
                       accuracy: 0.0001)
        XCTAssertTrue(result.currentWeek.isCurrentWeek)
        XCTAssertEqual(result.currentWeek.entryCount, 2)
        XCTAssertEqual(result.currentWeek.recordedDays, 2)
        XCTAssertEqual(result.currentWeek.totalCharacters, 14)
        XCTAssertEqual(result.currentWeek.medianCharacters ?? 0, 7, accuracy: 0.0001)
        XCTAssertEqual(result.recentTotalCharacters, 400)
        XCTAssertEqual(result.previousTotalCharacters, 200)
        XCTAssertEqual(result.changePercent ?? 0, 100, accuracy: 0.0001)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.detailLine.contains("变多约 100%"))
        XCTAssertTrue(result.detailLine.contains("不代表健康状态"))
    }

    func testJournalLengthCalendarInsufficientAndEmpty() {
        // 近 4 周只有 2 条，不足 3 条不比较；无日志周中位数为 nil 不填零。
        let entries = [
            entry(12, 7, 12, .symptom, title: "",
                  detail: String(repeating: "字", count: 30)),
            entry(12, 8, 12, .note, title: "",
                  detail: String(repeating: "字", count: 40))
        ]
        let result = RecordsDeepeningPhase4.journalLengthCalendar(
            entries: entries, now: date(12, 18), calendar: calendar)
        XCTAssertNil(result.changePercent)
        XCTAssertEqual(result.recentTotalCharacters, 70)
        XCTAssertEqual(result.completeWeeks.first?.entryCount, 0)
        XCTAssertNil(result.completeWeeks.first?.medianCharacters)
        XCTAssertTrue(result.detailLine.contains("各满 3 条才比较"))

        let empty = RecordsDeepeningPhase4.journalLengthCalendar(
            entries: [], now: date(12, 18), calendar: calendar)
        XCTAssertEqual(empty.currentWeek.entryCount, 0)
        XCTAssertNil(empty.changePercent)
        XCTAssertTrue(empty.detailLine.contains("还没有日志"))
    }
}
