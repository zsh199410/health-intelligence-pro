import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase5Tests: XCTestCase {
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

    // MARK: 用药季节趋势（now = 2026-12-18 周五，本季已走完 18 天）

    func testMedicationSeasonalTrend() {
        // 去年冬记 3 天（90 天占 3%）、今年秋记 6 天（91 天占 7%）、
        // 本季记 5 天（18 天占 28%）；症状不进统计，未来排除 1 条。
        let entries = [
            entry(2025, 12, 5, .medication), entry(2025, 12, 12, .medication),
            entry(2025, 12, 19, .medication),
            entry(2026, 9, 3, .medication), entry(2026, 9, 10, .medication),
            entry(2026, 9, 17, .medication), entry(2026, 9, 24, .medication),
            entry(2026, 10, 1, .medication), entry(2026, 10, 8, .medication),
            entry(2026, 12, 2, .medication), entry(2026, 12, 5, .medication),
            entry(2026, 12, 9, .medication), entry(2026, 12, 12, .medication),
            entry(2026, 12, 16, .medication),
            entry(2026, 12, 10, .symptom), entry(2026, 12, 25, .medication)
        ]
        let result = RecordsDeepeningPhase5.medicationSeasonalTrend(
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
        XCTAssertTrue(result.seasons[1].lineText.contains("没有用药记录"))
        XCTAssertTrue(result.seasons.last?.lineText.contains("占已走完 18 天的 28%") ?? false)
        // 本季 27.8% 对秋 6.6% 高约 21 个百分点、对去年冬 3.3% 高约 24 个百分点。
        XCTAssertTrue(result.summaryLine.contains(
            "本季与上一季比：记录天数占比高约 21 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "本季与去年同季比：记录天数占比高约 24 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("没记不等于没有用药"))
        XCTAssertTrue(result.summaryLine.contains("不能判断是否按医嘱用药"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testMedicationSeasonalTrendInsufficientAndEmpty() {
        // 本季只记 2 天，两边都先不比较。
        let entries = [
            entry(2026, 9, 3, .medication), entry(2026, 9, 10, .medication),
            entry(2026, 9, 17, .medication),
            entry(2026, 12, 2, .medication), entry(2026, 12, 9, .medication)
        ]
        let result = RecordsDeepeningPhase5.medicationSeasonalTrend(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertTrue(result.summaryLine.contains("本季与上一季记录天数还少，先不比较"))
        XCTAssertTrue(result.summaryLine.contains("本季与去年同季记录天数还少，先不比较"))

        let empty = RecordsDeepeningPhase5.medicationSeasonalTrend(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.seasons.map(\.entryCount), [0, 0, 0, 0, 0])
        XCTAssertEqual(empty.futureExcluded, 0)
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有用药"))
    }

    // MARK: 标签年龄分布（now = 2026-12-18）

    func testTagAgeDistribution() {
        // 头痛今天（共 2 条）、睡眠 6 天前、腰痛 28 天前、
        // 感冒 78 天前、过敏 108 天前；未来日志排除 1 条。
        let entries = [
            entry(2026, 12, 18, .symptom, title: "#头痛 又来了"),
            entry(2026, 12, 10, .symptom, detail: "还是 #头痛"),
            entry(2026, 12, 12, .note, title: "#睡眠 不错"),
            entry(2026, 11, 20, .symptom, title: "#腰痛"),
            entry(2026, 10, 1, .symptom, title: "#感冒"),
            entry(2026, 9, 1, .note, title: "#过敏"),
            entry(2026, 12, 25, .note, title: "#未来")
        ]
        let result = RecordsDeepeningPhase5.tagAgeDistribution(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.rows.map(\.tag), ["头痛", "睡眠", "腰痛", "感冒", "过敏"])
        XCTAssertEqual(result.rows.map(\.daysSinceLastSeen), [0, 6, 28, 78, 108])
        XCTAssertEqual(result.rows.first?.entryCount, 2)
        XCTAssertEqual(result.bucketCounts, [2, 1, 1, 1])
        XCTAssertEqual(result.medianAgeDays ?? 0, 28, accuracy: 0.0001)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.rows.first?.lineText.contains("今天还出现过") ?? false)
        XCTAssertTrue(result.detailLine.contains("共 5 个标签"))
        XCTAssertTrue(result.detailLine.contains("最近出现年龄中位数 28 天"))
        XCTAssertTrue(result.detailLine.contains("不代表相关问题消失"))
    }

    func testTagAgeBucketBoundariesAndEmpty() {
        // 年龄恰好 6/7/29/30/89/90 天，四档应为 1/2/2/1。
        let entries = [
            entry(2026, 12, 12, .note, title: "#甲"),
            entry(2026, 12, 11, .note, title: "#乙"),
            entry(2026, 11, 19, .note, title: "#丙"),
            entry(2026, 11, 18, .note, title: "#丁"),
            entry(2026, 9, 20, .note, title: "#戊"),
            entry(2026, 9, 19, .note, title: "#己")
        ]
        let result = RecordsDeepeningPhase5.tagAgeDistribution(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.rows.map(\.daysSinceLastSeen), [6, 7, 29, 30, 89, 90])
        XCTAssertEqual(result.bucketCounts, [1, 2, 2, 1])
        // 年龄中位数为 (29+30)/2 = 29.5。
        XCTAssertEqual(result.medianAgeDays ?? 0, 29.5, accuracy: 0.0001)
        XCTAssertTrue(result.detailLine.contains("最近出现年龄中位数 29.5 天"))

        let empty = RecordsDeepeningPhase5.tagAgeDistribution(
            entries: [entry(2026, 12, 1, .note, title: "没有标签")],
            now: date(2026, 12, 18), calendar: calendar)
        XCTAssertTrue(empty.rows.isEmpty)
        XCTAssertEqual(empty.bucketCounts, [0, 0, 0, 0])
        XCTAssertNil(empty.medianAgeDays)
        XCTAssertTrue(empty.detailLine.contains("还没有带 #标签 的日志"))
    }
}
