import XCTest
@testable import HealthCore

final class RecordsDeepeningTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func entry(_ month: Int, _ day: Int,
                       _ category: JournalEntry.Category = .note,
                       title: String = "记录", detail: String = "") -> JournalEntry {
        JournalEntry(timestamp: date(month, day), category: category,
                     title: title, detail: detail)
    }

    // MARK: 月统计

    func testMonthStatsCountsAndCategories() {
        let now = date(12, 17)
        let entries = [
            entry(12, 1, .symptom), entry(12, 2, .symptom),
            entry(12, 2, .medication), entry(12, 17, .note),
            entry(11, 3), entry(11, 10), entry(11, 20),
            entry(10, 5)
        ]
        let stats = RecordsDeepening.monthStats(entries: entries, now: now,
                                                calendar: calendar)
        XCTAssertEqual(stats.currentMonthCount, 4)
        XCTAssertEqual(stats.previousMonthCount, 3)
        XCTAssertEqual(stats.recordedDays, 3)
        XCTAssertEqual(stats.elapsedDays, 17)
        XCTAssertEqual(stats.categoryCounts.map(\.count), [2, 1, 1])
        XCTAssertEqual(stats.futureExcluded, 0)
        XCTAssertTrue(stats.detailLine.contains("本月已记 4 条（3/17 天有记录）"))
        XCTAssertTrue(stats.detailLine.contains("比上月整月多 1 条"))
    }

    func testMonthStatsEmptyAndFutureExcluded() {
        let now = date(12, 17)
        let empty = RecordsDeepening.monthStats(entries: [], now: now,
                                                calendar: calendar)
        XCTAssertEqual(empty.currentMonthCount, 0)
        XCTAssertTrue(empty.detailLine.contains("没记录不等于没发生"))

        let future = RecordsDeepening.monthStats(
            entries: [entry(12, 25), entry(12, 1)], now: now, calendar: calendar)
        XCTAssertEqual(future.currentMonthCount, 1)
        XCTAssertEqual(future.futureExcluded, 1)
    }

    // MARK: 标签

    func testHashtagParsing() {
        XCTAssertEqual(RecordsDeepening.hashtags(in: "#头痛 今天 #睡眠 差，#头痛"),
                       ["头痛", "睡眠"])
        XCTAssertEqual(RecordsDeepening.hashtags(in: "没有标签"), [])
        XCTAssertEqual(RecordsDeepening.hashtags(in: "# 只有井号"), [])
    }

    func testTagTrendsRecentVsPrior() {
        let now = date(12, 17)
        // 近 30 天窗口：11-18 起；此前 30 天：10-19 至 11-17。
        let entries = [
            entry(12, 10, title: "#头痛 又犯"),
            entry(12, 1, title: "记录", detail: "#头痛 #睡眠"),
            entry(11, 20, title: "#睡眠 不好"),
            entry(11, 1, title: "#头痛"),
            entry(10, 25, title: "#运动"),
            entry(9, 1, title: "#太旧 不计")
        ]
        let trends = RecordsDeepening.tagTrends(entries: entries, now: now)
        XCTAssertEqual(trends.map(\.tag), ["头痛", "睡眠", "运动"])
        XCTAssertEqual(trends[0].recentCount, 2)
        XCTAssertEqual(trends[0].priorCount, 1)
        XCTAssertEqual(trends[1].recentCount, 2)
        XCTAssertEqual(trends[1].priorCount, 0)
        XCTAssertTrue(trends[1].detailLine.contains("此前 30 天没有"))
        XCTAssertEqual(trends[2].recentCount, 0)
        XCTAssertEqual(trends[2].priorCount, 1)
    }

    func testTagTrendsEmptyWithoutHashtags() {
        let trends = RecordsDeepening.tagTrends(
            entries: [entry(12, 1), entry(12, 2)], now: date(12, 17))
        XCTAssertTrue(trends.isEmpty)
    }

    // MARK: 完整度

    func testCompletenessCounts() {
        let now = date(12, 17)
        let recordedAts: [Date?] = [date(12, 16), date(12, 1), nil, date(11, 1)]
        let entries = [
            entry(12, 1, detail: "写了详情"),
            entry(12, 2, detail: "  "),
            entry(12, 3)
        ]
        let result = RecordsDeepening.completeness(
            metricRecordedAts: recordedAts, entries: entries, now: now)
        XCTAssertEqual(result.metricTotal, 4)
        XCTAssertEqual(result.metricRecent, 1)
        XCTAssertEqual(result.metricStale, 2)
        XCTAssertEqual(result.metricMissing, 1)
        XCTAssertEqual(result.journalTotal, 3)
        XCTAssertEqual(result.journalWithDetail, 1)
        XCTAssertTrue(result.detailLine.contains("暂无或陈旧不等于正常"))
    }

    func testCompletenessEmpty() {
        let result = RecordsDeepening.completeness(
            metricRecordedAts: [], entries: [], now: date(12, 17))
        XCTAssertEqual(result.metricTotal, 0)
        XCTAssertTrue(result.detailLine.contains("日志暂无"))
    }
}
