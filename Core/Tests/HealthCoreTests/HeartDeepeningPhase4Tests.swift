import XCTest
@testable import HealthCore

final class HeartDeepeningPhase4Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五），本周自 12 月 14 日（周一）起。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(daysAgo: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(byAdding: .day, value: -daysAgo,
                                             to: now)!,
                   value: value)
    }

    // MARK: - 呼吸周历

    func testRespiratoryWeeklyCalendarAndLatestNight() {
        // 12月7日起一周（10/9/8 天前）：16/15/17，中位数 16，最高 17
        // 本周（3/1/0 天前）：14、14.5，今天两点 13/15 取日中位数 14，
        //   周中位数 14，最高 14.5；未来点剔除
        // 全窗日值 16/15/17/14/14.5/14，中位数 (14.5+15)/2 = 14.75
        // 最近一夜 13.5，差 -1.25
        let result = RespiratoryWeeklyCalendar.summarize(
            points: [point(daysAgo: 10, 16), point(daysAgo: 9, 15),
                     point(daysAgo: 8, 17),
                     point(daysAgo: 3, 14), point(daysAgo: 1, 14.5),
                     point(daysAgo: 0, 13), point(daysAgo: 0, 15),
                     point(daysAgo: -1, 20)],
            latestNightRespiratory: 13.5,
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 8)
        XCTAssertEqual(result.weeksWithData, 2)
        XCTAssertEqual(result.recordedDays, 6)
        XCTAssertEqual(result.overallMedianDaily, 14.75)
        XCTAssertEqual(result.latestNightDelta, -1.25)
        let current = result.weeks.last!
        XCTAssertTrue(current.isCurrentWeek)
        XCTAssertEqual(current.recordedDays, 3)
        XCTAssertEqual(current.medianDaily, 14)
        XCTAssertEqual(current.maxDaily, 14.5)
        XCTAssertTrue(current.lineText(calendar: calendar)
            .contains("本周至今（12月14日起）：日均中位数 14.0 次/分 · 有记录 3 天 · 最高日均 14.5 次/分"))
        XCTAssertTrue(result.summaryLine.contains("比日均中位数低"))
        XCTAssertTrue(result.summaryLine.contains("不等于睡眠呼吸"))
        XCTAssertTrue(result.summaryLine.contains("不冒充逐夜趋势"))
    }

    func testRespiratoryWeeklyCalendarEmptyWithNightOnly() {
        let result = RespiratoryWeeklyCalendar.summarize(
            points: [], latestNightRespiratory: 14,
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeksWithData, 0)
        XCTAssertEqual(result.recordedDays, 0)
        XCTAssertNil(result.overallMedianDaily)
        XCTAssertNil(result.latestNightDelta)
        XCTAssertTrue(result.weeks.allSatisfy { $0.recordedDays == 0 && $0.medianDaily == nil })
        XCTAssertTrue(result.summaryLine.contains("没有可读取的呼吸频率日均记录"))
        XCTAssertTrue(result.summaryLine.contains("最近一夜睡眠中最新样本 14.0 次/分"))
        XCTAssertTrue(result.weeks.last!.lineText(calendar: calendar)
            .contains("本周至今（12月14日起）：没有记录"))
    }

    func testRespiratoryWeeklyCalendarNoNightSample() {
        let result = RespiratoryWeeklyCalendar.summarize(
            points: [point(daysAgo: 1, 15)],
            latestNightRespiratory: nil,
            now: now, calendar: calendar)
        XCTAssertEqual(result.recordedDays, 1)
        XCTAssertNil(result.latestNight)
        XCTAssertTrue(result.summaryLine.contains("最近一夜没有睡眠窗内样本"))
    }

    // MARK: - 睡眠腕温趋势

    func testWristTemperatureTrendComparisonAndRange() {
        // 前段（20–15 天前）6 天恒 36.0，中位数 36.0
        // 近段（6–1 天前）6 天恒 36.4，中位数 36.4，差 +0.4
        // 12 天值六个 36.0 六个 36.4：P25 = 36.0，P75 = 36.4
        // 今天的点未过完不进窗，未来点剔除
        var points: [TrendPoint] = []
        for daysAgo in 15...20 { points.append(point(daysAgo: daysAgo, 36.0)) }
        for daysAgo in 1...6 { points.append(point(daysAgo: daysAgo, 36.4)) }
        points.append(point(daysAgo: 0, 38.0))
        points.append(point(daysAgo: -1, 38.0))
        let result = WristTemperatureTrend.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.recordedDays, 12)
        XCTAssertEqual(result.recentDays, 6)
        XCTAssertEqual(result.priorDays, 6)
        XCTAssertEqual(result.recentMedian, 36.4)
        XCTAssertEqual(result.priorMedian, 36.0)
        XCTAssertEqual(result.medianDelta ?? 0, 0.4, accuracy: 0.001)
        XCTAssertEqual(result.latestValue, 36.4)
        XCTAssertEqual(result.latestAgeDays, 1)
        XCTAssertEqual(result.typicalLow, 36.0)
        XCTAssertEqual(result.typicalHigh, 36.4)
        XCTAssertTrue(result.summaryLine
            .contains("近 14 天中位数 36.4°C，再前 14 天 36.0°C，高 0.4°C"))
        XCTAssertTrue(result.summaryLine.contains("个人常见范围 36.0–36.4°C"))
        XCTAssertTrue(result.summaryLine.contains("不是核心体温"))
        XCTAssertTrue(result.summaryLine.contains("不能当发热判断"))
    }

    func testWristTemperatureTrendInsufficientSegments() {
        // 只有近段 3 天：不比较两段，常见范围不足 7 天不给
        let result = WristTemperatureTrend.summarize(
            points: [point(daysAgo: 3, 36.1), point(daysAgo: 2, 36.2),
                     point(daysAgo: 1, 36.3)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.recordedDays, 3)
        XCTAssertEqual(result.recentDays, 3)
        XCTAssertEqual(result.priorDays, 0)
        XCTAssertNil(result.medianDelta)
        XCTAssertNil(result.typicalLow)
        XCTAssertNil(result.typicalHigh)
        XCTAssertEqual(result.latestValue, 36.3)
        XCTAssertTrue(result.summaryLine.contains("暂不比较两段走向"))
    }

    func testWristTemperatureTrendEmptyAndTodayOnly() {
        // 只有今天（未过完）的点：完整日口径下无记录，不填零
        let result = WristTemperatureTrend.summarize(
            points: [point(daysAgo: 0, 36.5)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.recordedDays, 0)
        XCTAssertNil(result.latestValue)
        XCTAssertNil(result.latestAgeDays)
        XCTAssertTrue(result.summaryLine.contains("没有可读取的睡眠腕温记录"))
        XCTAssertTrue(result.summaryLine.contains("不代表体温正常"))
    }
}
