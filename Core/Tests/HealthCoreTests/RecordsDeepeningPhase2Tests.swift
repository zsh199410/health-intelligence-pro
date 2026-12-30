import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase2Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func entry(_ month: Int, _ day: Int,
                       _ category: JournalEntry.Category = .note) -> JournalEntry {
        JournalEntry(timestamp: date(month, day), category: category,
                     title: "记录", detail: "")
    }

    // MARK: 症状频次月历（now = 2026-12-17 周四，12 月 31 天，1 日周二）

    func testSymptomCalendarCountsOnlySymptoms() {
        let now = date(12, 17)
        let entries = [
            entry(12, 1, .symptom), entry(12, 1, .symptom),
            entry(12, 2, .symptom), entry(12, 17, .symptom),
            entry(12, 3, .medication), entry(12, 4, .note),
            entry(11, 20, .symptom), entry(11, 21, .note),
            entry(12, 25, .symptom)
        ]
        let result = RecordsDeepeningPhase2.symptomMonthCalendar(
            entries: entries, now: now, calendar: calendar)
        XCTAssertEqual(result.days.count, 31)
        XCTAssertEqual(result.leadingBlankCount, 1) // 1 日周二，周一为第一列空 1 格
        XCTAssertEqual(result.totalCount, 4)
        XCTAssertEqual(result.recordedDays, 3)
        XCTAssertEqual(result.elapsedDays, 17)
        XCTAssertEqual(result.maxDayCount, 2)
        XCTAssertEqual(result.busiestDay, 1)
        XCTAssertEqual(result.previousMonthCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.days[0].count, 2)
        XCTAssertEqual(result.days[2].count, 0) // 3 日只有用药，不进月历
        XCTAssertEqual(result.days[16].count, 1)
        XCTAssertFalse(result.days[16].isFuture)
        XCTAssertTrue(result.days[17].isFuture) // 18 日尚未到来
        XCTAssertEqual(result.days[24].count, 0) // 未来症状已排除
        XCTAssertTrue(result.detailLine.contains("本月记下症状 4 条，分布在 3/17 天"))
        XCTAssertTrue(result.detailLine.contains("1 日最多（2 条）"))
        XCTAssertTrue(result.detailLine.contains("不作诊断"))
    }

    func testSymptomCalendarEmpty() {
        let result = RecordsDeepeningPhase2.symptomMonthCalendar(
            entries: [entry(12, 3, .medication), entry(12, 4, .note)],
            now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.totalCount, 0)
        XCTAssertEqual(result.recordedDays, 0)
        XCTAssertEqual(result.maxDayCount, 0)
        XCTAssertNil(result.busiestDay)
        XCTAssertTrue(result.detailLine.contains("没记不等于没发生"))
    }

    // MARK: 日志连续天数

    func testStreakCurrentAndLongest() {
        let now = date(12, 17)
        // 当前连续 14–17 日共 4 天（17 日两条只算一天）；
        // 历史最长 1–5 日共 5 天。
        let entries = [14, 15, 16, 17, 17, 1, 2, 3, 4, 5].map { entry(12, $0) }
        let result = RecordsDeepeningPhase2.journalStreak(
            entries: entries, now: now, calendar: calendar)
        XCTAssertEqual(result.currentStreak, 4)
        XCTAssertTrue(result.recordedToday)
        XCTAssertEqual(result.longestStreak, 5)
        XCTAssertEqual(result.totalRecordedDays, 9)
        XCTAssertEqual(result.daysSinceLastRecord, 0)
        XCTAssertTrue(result.detailLine.contains("已连续记录 4 天"))
    }

    func testStreakAliveWhenOnlyYesterday() {
        let result = RecordsDeepeningPhase2.journalStreak(
            entries: [entry(12, 15), entry(12, 16)],
            now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.currentStreak, 2)
        XCTAssertFalse(result.recordedToday)
        XCTAssertEqual(result.daysSinceLastRecord, 1)
        XCTAssertTrue(result.detailLine.contains("今天还没记"))
    }

    func testStreakBrokenAndCrossMonthLongest() {
        // 11-29、11-30、12-01、12-02 跨月衔接共 4 天；之后再无记录。
        let entries = [entry(11, 29), entry(11, 30), entry(12, 1), entry(12, 2)]
        let result = RecordsDeepeningPhase2.journalStreak(
            entries: entries, now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.currentStreak, 0)
        XCTAssertEqual(result.longestStreak, 4)
        XCTAssertEqual(result.totalRecordedDays, 4)
        XCTAssertEqual(result.daysSinceLastRecord, 15)
        XCTAssertTrue(result.detailLine.contains("上次记录是 15 天前"))
        XCTAssertTrue(result.detailLine.contains("断了不代表身体出了问题"))
    }

    func testStreakEmptyAndFutureExcluded() {
        let empty = RecordsDeepeningPhase2.journalStreak(
            entries: [], now: date(12, 17), calendar: calendar)
        XCTAssertEqual(empty.currentStreak, 0)
        XCTAssertNil(empty.daysSinceLastRecord)
        XCTAssertTrue(empty.detailLine.contains("还没有日志"))

        let futureOnly = RecordsDeepeningPhase2.journalStreak(
            entries: [entry(12, 25)], now: date(12, 17), calendar: calendar)
        XCTAssertEqual(futureOnly.currentStreak, 0)
        XCTAssertEqual(futureOnly.futureExcluded, 1)
        XCTAssertNil(futureOnly.daysSinceLastRecord)
    }
}
