import XCTest
@testable import HealthCore

final class HeartDeepeningPhase2Tests: XCTestCase {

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

    private func point(daysAgo: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(byAdding: .day, value: -daysAgo,
                                             to: now)!,
                   value: value)
    }

    // MARK: - 恢复心率趋势

    func testRecoveryTrendDeltaAndSameDayMedian() {
        // 近 30 天：今天两点 30/34 取日中位数 32，5 天前 32，10 天前 28
        //   → 日值 [32, 32, 28]，中位数 32
        // 此前 30 天：40 天前 24，45 天前 26，50 天前 22 → 中位数 24
        // 差 +8；共 6 天，常见范围需 7 天故为 nil
        let trend = RecoveryHeartRateTrend.summarize(
            points: [point(daysAgo: 0, 30), point(daysAgo: 0, 34),
                     point(daysAgo: 5, 32), point(daysAgo: 10, 28),
                     point(daysAgo: 40, 24), point(daysAgo: 45, 26),
                     point(daysAgo: 50, 22)],
            now: now, calendar: calendar)
        XCTAssertEqual(trend.recordedDays, 6)
        XCTAssertEqual(trend.latestValue, 32)
        XCTAssertEqual(trend.latestAgeDays, 0)
        XCTAssertEqual(trend.recentMedian, 32)
        XCTAssertEqual(trend.priorMedian, 24)
        XCTAssertEqual(trend.delta, 8)
        XCTAssertNil(trend.typicalLow)
        XCTAssertTrue(trend.lineText.contains("比此前 30 天高 8 次/分"))
        XCTAssertTrue(trend.lineText.contains("不套外部标准判好坏"))
    }

    func testRecoveryTrendTypicalRangeAndAge() {
        // 7 天日值 20/22/24/26/28/30/32：P25 排名 1.5 → 23，P75 排名 4.5 → 29
        // 最新在 3 天前；近 30 天 7 天、此前 30 天 0 天 → 不比较
        let values: [Double] = [20, 22, 24, 26, 28, 30, 32]
        let points = values.enumerated().map { index, value in
            point(daysAgo: 3 + index * 3, value)
        }
        // daysAgo 依次 3/6/9/12/15/18/21，最新值是 20（3 天前）
        let trend = RecoveryHeartRateTrend.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(trend.recordedDays, 7)
        XCTAssertEqual(trend.latestValue, 20)
        XCTAssertEqual(trend.latestAgeDays, 3)
        XCTAssertEqual(trend.typicalLow, 23)
        XCTAssertEqual(trend.typicalHigh, 29)
        XCTAssertNil(trend.delta)
        XCTAssertTrue(trend.lineText.contains("个人常见范围 23–29 次/分"))
        XCTAssertTrue(trend.lineText.contains("暂不比较走向"))
    }

    func testRecoveryTrendEmptyFutureAndNegative() {
        let empty = RecoveryHeartRateTrend.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.recordedDays, 0)
        XCTAssertNil(empty.latestValue)
        XCTAssertTrue(empty.lineText.contains("不代表恢复不好"))

        // 未来点剔除；负落差保留；90 天窗外（100 天前）剔除
        let trend = RecoveryHeartRateTrend.summarize(
            points: [point(daysAgo: -1, 40), point(daysAgo: 2, -2),
                     point(daysAgo: 100, 35)],
            now: now, calendar: calendar)
        XCTAssertEqual(trend.recordedDays, 1)
        XCTAssertEqual(trend.latestValue, -2)
        XCTAssertEqual(trend.latestAgeDays, 2)
    }

    // MARK: - 静息心率周历

    func testRestingWeeklyCalendarMediansAndDelta() {
        // 8 周（周一起）：10/26、11/2、11/9、11/16、11/23、11/30、12/7、12/14
        // 11/30 周：56/57/58 → 中位数 57；12/7 周：58/58/59 → 58
        // 本周（12/14 起）：60/62 → 61；整周差 58-57=+1
        func date(_ month: Int, _ day: Int, _ value: Double) -> TrendPoint {
            TrendPoint(recordedAt: calendar.date(from: DateComponents(
                year: 2026, month: month, day: day, hour: 8))!, value: value)
        }
        let result = RestingHeartRateWeeklyCalendar.summarize(
            points: [date(11, 30, 56), date(12, 1, 57), date(12, 2, 58),
                     date(12, 7, 58), date(12, 8, 58), date(12, 9, 59),
                     date(12, 14, 60), date(12, 16, 62)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 8)
        XCTAssertEqual(result.weeksWithData, 3)
        XCTAssertEqual(result.weeks[5].median, 57)
        XCTAssertEqual(result.weeks[6].median, 58)
        XCTAssertEqual(result.weeks[7].median, 61)
        XCTAssertEqual(result.weeks[7].recordedDays, 2)
        XCTAssertTrue(result.weeks[7].isCurrentWeek)
        XCTAssertNil(result.weeks[0].median)
        XCTAssertEqual(result.fullWeekDelta, 1)
        XCTAssertTrue(result.weeks[7].lineText(calendar: calendar)
            .contains("本周至今（12月14日起）：中位数 61 次/分"))
        XCTAssertTrue(result.weeks[0].lineText(calendar: calendar)
            .contains("没有记录"))
        XCTAssertTrue(result.summaryLine.contains("高 1 次/分"))
    }

    func testRestingWeeklyCalendarEmptyAndInsufficientFullWeeks() {
        let empty = RestingHeartRateWeeklyCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.weeksWithData, 0)
        XCTAssertNil(empty.fullWeekDelta)
        XCTAssertTrue(empty.summaryLine.contains("不代表异常"))

        // 只有本周有记录：整周不足两周，不比较；零值剔除
        let result = RestingHeartRateWeeklyCalendar.summarize(
            points: [point(daysAgo: 1, 60), point(daysAgo: 2, 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeksWithData, 1)
        XCTAssertEqual(result.weeks[7].recordedDays, 1)
        XCTAssertNil(result.fullWeekDelta)
        XCTAssertTrue(result.summaryLine.contains("暂不比较周间走向"))
    }
}
