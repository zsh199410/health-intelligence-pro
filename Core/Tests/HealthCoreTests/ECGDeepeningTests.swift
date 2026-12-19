import XCTest
@testable import HealthCore

final class ECGDeepeningTests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-17 12:00（上海，周四）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 17,
                                           hour: 12))!
    }

    private func record(month: Int, day: Int, hour: Int = 9,
                        classification: String = "窦性心律") -> ECGSummary {
        ECGSummary(id: UUID(),
                   recordedAt: calendar.date(from: DateComponents(
                       year: 2026, month: month, day: day, hour: hour))!,
                   classification: classification,
                   averageHeartRate: 70)
    }

    func testWeeklyCalendarCountsStreakAndAverage() {
        // 8 周（周一起）：10/26、11/2、11/9、11/16、11/23、11/30、12/7、12/14
        let records = [
            record(month: 10, day: 27),
            record(month: 11, day: 24), record(month: 11, day: 25),
            record(month: 12, day: 8),
            record(month: 12, day: 15), record(month: 12, day: 15, hour: 20),
            record(month: 12, day: 16),
            record(month: 12, day: 20), // 未来，排除
            record(month: 10, day: 20), // 窗口外，排除
        ]
        let result = ECGWeeklyCalendar.summarize(records: records, now: now,
                                                 calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.count), [1, 0, 0, 0, 2, 0, 1, 3])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.weeks.last?.measuredDays, 2)
        XCTAssertEqual(result.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(result.currentStreakWeeks, 2)
        XCTAssertEqual(result.longestEmptyStreakWeeks, 3)
        // 整周 7 周共 4 条，平均约 0.571
        XCTAssertEqual(result.averagePerFullWeek ?? 0, 4.0 / 7.0, accuracy: 0.001)
        XCTAssertTrue(result.summaryLine.contains("最近 8 周共 7 条"))
        XCTAssertTrue(result.summaryLine.contains("整周平均每周 0.6 条"))
        XCTAssertTrue(result.summaryLine.contains("已连续 2 周都有测量"))
        XCTAssertTrue(result.summaryLine.contains("最长连续 3 周没测"))
        XCTAssertEqual(result.weeks.last?.lineText(calendar: calendar),
                       "本周至今（12月14日起）：3 条 · 有测 2 天")
        XCTAssertEqual(result.weeks[1].lineText(calendar: calendar),
                       "11月2日起一周：没有记录")
    }

    func testWeeklyCalendarEmptyAndCurrentWeekOnly() {
        let empty = ECGWeeklyCalendar.summarize(records: [], now: now,
                                                calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.currentStreakWeeks, 0)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        let onlyCurrent = ECGWeeklyCalendar.summarize(
            records: [record(month: 12, day: 16)], now: now, calendar: calendar)
        XCTAssertEqual(onlyCurrent.currentStreakWeeks, 1)
        XCTAssertTrue(onlyCurrent.summaryLine.contains("本周已有测量"))
        // 前 7 个整周全空
        XCTAssertEqual(onlyCurrent.longestEmptyStreakWeeks, 7)
    }

    func testMonthlyComparisonShares() {
        let records = [
            record(month: 12, day: 2), record(month: 12, day: 10),
            record(month: 12, day: 15),
            record(month: 12, day: 16, classification: "房颤"),
            record(month: 11, day: 5), record(month: 11, day: 20),
            record(month: 11, day: 8, classification: "房颤"),
            record(month: 11, day: 22, classification: "房颤"),
            record(month: 10, day: 31), // 上上月，排除
            record(month: 12, day: 25), // 未来，排除
        ]
        let result = ECGMonthlyComparison.compare(records: records, now: now,
                                                  calendar: calendar)
        XCTAssertEqual(result.thisMonthTotal, 4)
        XCTAssertEqual(result.lastMonthTotal, 4)
        XCTAssertEqual(result.elapsedDaysThisMonth, 17)
        XCTAssertTrue(result.isComparable)
        XCTAssertTrue(result.summaryLine.contains("本月已过 17 天共 4 条"))
        XCTAssertTrue(result.summaryLine.contains("上月整月 4 条"))
        XCTAssertTrue(result.summaryLine.contains("条数别直接比多少"))
        // 窦性 3/4=75% 对 2/4=50%，升 25 个百分点；房颤反之
        XCTAssertEqual(result.rows.first?.classification, "窦性心律")
        XCTAssertEqual(result.rows.first?.lineText,
                       "本月 3 条 · 上月 2 条 · 占比升 25 个百分点")
        XCTAssertEqual(result.rows.last?.lineText,
                       "本月 1 条 · 上月 2 条 · 占比降 25 个百分点")
    }

    func testMonthlyComparisonOneSided() {
        let onlyLast = ECGMonthlyComparison.compare(
            records: [record(month: 11, day: 10)], now: now, calendar: calendar)
        XCTAssertFalse(onlyLast.isComparable)
        XCTAssertTrue(onlyLast.summaryLine.contains("本月至今还没有记录"))
        XCTAssertTrue(onlyLast.summaryLine.contains("没测不等于变好或变差"))
        XCTAssertNil(onlyLast.rows.first?.thisMonthShare)

        let onlyThis = ECGMonthlyComparison.compare(
            records: [record(month: 12, day: 10)], now: now, calendar: calendar)
        XCTAssertTrue(onlyThis.summaryLine.contains("上月没有记录"))
        XCTAssertNil(onlyThis.rows.first?.shareDeltaPoints)

        let empty = ECGMonthlyComparison.compare(records: [], now: now,
                                                 calendar: calendar)
        XCTAssertTrue(empty.summaryLine.contains("构成无从比较"))
        XCTAssertTrue(empty.rows.isEmpty)
    }
}
