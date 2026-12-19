import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase6Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day,
                                           hour: 12))!
    }

    private func entry(_ year: Int, _ month: Int, _ day: Int,
                       _ category: JournalEntry.Category,
                       title: String = "记录", detail: String = "") -> JournalEntry {
        JournalEntry(timestamp: date(year, month, day), category: category,
                     title: title, detail: detail)
    }

    // MARK: 症状季节趋势（now = 2026-12-18 周五，本季已走完 18 天）

    func testSymptomSeasonalTrend() {
        // 去年冬记 3 天（90 天占 3%）、今年秋记 6 天（91 天占 7%）、
        // 本季记 5 天（18 天占 28%）；用药不进统计，未来排除 1 条。
        let entries = [
            entry(2025, 12, 5, .symptom), entry(2025, 12, 12, .symptom),
            entry(2025, 12, 19, .symptom),
            entry(2026, 9, 3, .symptom), entry(2026, 9, 10, .symptom),
            entry(2026, 9, 17, .symptom), entry(2026, 9, 24, .symptom),
            entry(2026, 10, 1, .symptom), entry(2026, 10, 8, .symptom),
            entry(2026, 12, 2, .symptom), entry(2026, 12, 5, .symptom),
            entry(2026, 12, 9, .symptom), entry(2026, 12, 12, .symptom),
            entry(2026, 12, 16, .symptom),
            entry(2026, 12, 10, .medication), entry(2026, 12, 25, .symptom)
        ]
        let result = RecordsDeepeningPhase6.symptomSeasonalTrend(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.seasons.map(\.entryCount), [3, 0, 0, 6, 5])
        XCTAssertEqual(result.seasons.map(\.recordedDays), [3, 0, 0, 6, 5])
        XCTAssertEqual(result.seasons.map(\.elapsedDays), [90, 92, 92, 91, 18])
        XCTAssertEqual(result.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(result.seasons.last?.recordedDayShare ?? 0,
                       5.0 / 18.0, accuracy: 0.0001)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.seasons[1].lineText.contains("没有症状记录"))
        XCTAssertTrue(result.seasons.last?.lineText.contains("占已走完 18 天的 28%") ?? false)
        // 本季 27.8% 对秋 6.6% 高约 21 个百分点、对去年冬 3.3% 高约 24 个百分点。
        XCTAssertTrue(result.summaryLine.contains(
            "本季与上一季比：记录天数占比高约 21 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "本季与去年同季比：记录天数占比高约 24 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("没记不等于没有症状"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testSymptomSeasonalTrendInsufficientAndEmpty() {
        // 本季只记 2 天，两边都先不比较。
        let entries = [
            entry(2026, 9, 3, .symptom), entry(2026, 9, 10, .symptom),
            entry(2026, 9, 17, .symptom),
            entry(2026, 12, 2, .symptom), entry(2026, 12, 9, .symptom)
        ]
        let result = RecordsDeepeningPhase6.symptomSeasonalTrend(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertTrue(result.summaryLine.contains("本季与上一季记录天数还少，先不比较"))
        XCTAssertTrue(result.summaryLine.contains("本季与去年同季记录天数还少，先不比较"))

        let empty = RecordsDeepeningPhase6.symptomSeasonalTrend(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.seasons.map(\.entryCount), [0, 0, 0, 0, 0])
        XCTAssertEqual(empty.futureExcluded, 0)
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    // MARK: 日志年龄分布（now = 2026-12-18）

    func testJournalAgeDistribution() {
        // 年龄 0/3/10/20/45/100/200 天，四档 2/2/1/2，
        // 占比 29/29/14/29%，中位数 20 天；未来排除 1 条。
        let entries = [
            entry(2026, 12, 18, .symptom), entry(2026, 12, 15, .note),
            entry(2026, 12, 8, .medication), entry(2026, 11, 28, .note),
            entry(2026, 11, 3, .symptom), entry(2026, 9, 9, .note),
            entry(2026, 6, 1, .note), entry(2026, 12, 25, .note)
        ]
        let result = RecordsDeepeningPhase6.journalAgeDistribution(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.buckets.map(\.entryCount), [2, 2, 1, 2])
        XCTAssertEqual(result.buckets.map(\.label),
                       ["近 7 天", "7–29 天前", "30–89 天前", "90 天及以上前"])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.buckets[0].share, 2.0 / 7.0, accuracy: 0.0001)
        XCTAssertEqual(result.medianAgeDays ?? 0, 20, accuracy: 0.0001)
        XCTAssertEqual(result.daysSinceLatest, 0)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.buckets[0].lineText.contains("近 7 天：2 条，占 29%"))
        XCTAssertTrue(result.buckets[2].lineText.contains("30–89 天前：1 条，占 14%"))
        XCTAssertTrue(result.detailLine.contains("共 7 条日志"))
        XCTAssertTrue(result.detailLine.contains("最近一条是今天记的"))
        XCTAssertTrue(result.detailLine.contains("年龄中位数 20 天"))
        XCTAssertTrue(result.detailLine.contains("久没记录不代表相关问题消失"))
        XCTAssertTrue(result.detailLine.contains("1 条记录时间在未来"))
    }

    func testJournalAgeBucketBoundariesAndEmpty() {
        // 年龄恰好 6/7/29/30/89/90 天，四档应为 1/2/2/1。
        let entries = [
            entry(2026, 12, 12, .note), entry(2026, 12, 11, .note),
            entry(2026, 11, 19, .note), entry(2026, 11, 18, .note),
            entry(2026, 9, 20, .note), entry(2026, 9, 19, .note)
        ]
        let result = RecordsDeepeningPhase6.journalAgeDistribution(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.buckets.map(\.entryCount), [1, 2, 2, 1])
        XCTAssertEqual(result.totalCount, 6)
        // 年龄中位数为 (29+30)/2 = 29.5，最近一条 6 天前。
        XCTAssertEqual(result.medianAgeDays ?? 0, 29.5, accuracy: 0.0001)
        XCTAssertEqual(result.daysSinceLatest, 6)
        XCTAssertTrue(result.detailLine.contains("最近一条是 6 天前记的"))
        XCTAssertTrue(result.detailLine.contains("年龄中位数 29.5 天"))

        let empty = RecordsDeepeningPhase6.journalAgeDistribution(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.buckets.map(\.entryCount), [0, 0, 0, 0])
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.medianAgeDays)
        XCTAssertNil(empty.daysSinceLatest)
        XCTAssertTrue(empty.detailLine.contains("还没有日志"))
    }
}
