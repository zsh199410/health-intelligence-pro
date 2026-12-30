import XCTest
@testable import HealthCore

final class HeartDeepeningPhase3Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-17 12:00（上海，周四），本周自 12 月 14 日（周一）起。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 17,
                                           hour: 12))!
    }

    private func point(daysAgo: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(byAdding: .day, value: -daysAgo,
                                             to: now)!,
                   value: value)
    }

    // MARK: - 心率区间停留周历

    func testZoneWeeklyCalendarDominantShiftAndSameDayMedian() {
        // 11月23日起一周（24/23/22 天前）：85/88/82 全落 80–99，主导区 2，中位数 85
        // 12月7日起一周（10/9/8 天前）：10 天前两点 72/76 取日中位数 74，
        //   另 74/68 全落 60–79，主导区 1，周中位数 74
        // 本周（1/0 天前）：105 落 100 及以上、58 落低于 60，并列取较低区 0，
        //   中位数 (58+105)/2 = 81.5；未来点剔除
        let calendarResult = HeartRateZoneWeeklyCalendar.summarize(
            points: [point(daysAgo: 24, 85), point(daysAgo: 23, 88),
                     point(daysAgo: 22, 82),
                     point(daysAgo: 10, 72), point(daysAgo: 10, 76),
                     point(daysAgo: 9, 74), point(daysAgo: 8, 68),
                     point(daysAgo: 1, 105), point(daysAgo: 0, 58),
                     point(daysAgo: -1, 70)],
            now: now, calendar: calendar)
        XCTAssertEqual(calendarResult.weeks.count, 8)
        XCTAssertEqual(calendarResult.weeksWithData, 3)
        XCTAssertEqual(calendarResult.earliestFullWeekDominant, 2)
        XCTAssertEqual(calendarResult.latestFullWeekDominant, 1)
        let current = calendarResult.weeks.last!
        XCTAssertTrue(current.isCurrentWeek)
        XCTAssertEqual(current.zoneDayCounts, [1, 0, 0, 1])
        XCTAssertEqual(current.dominantZoneIndex, 0)
        XCTAssertEqual(current.medianDailyRate, 81.5)
        XCTAssertTrue(current.lineText(calendar: calendar)
            .contains("本周至今（12月14日起）：有记录 2 天，低于 60 1 天、100 及以上 1 天，多落在低于 60"))
        XCTAssertTrue(calendarResult.summaryLine
            .contains("窗口内最早整周多落在80–99，最近整周多落在60–79"))
        XCTAssertTrue(calendarResult.summaryLine.contains("不是运动心率区间"))
    }

    func testZoneWeeklyCalendarBoundaries() {
        // 区间下限含本数：59.9→低于 60、60→60–79、80→80–99、100→100 及以上
        let result = HeartRateZoneWeeklyCalendar.summarize(
            points: [point(daysAgo: 3, 59.9), point(daysAgo: 2, 60),
                     point(daysAgo: 1, 80), point(daysAgo: 0, 100)],
            now: now, calendar: calendar)
        let current = result.weeks.last!
        XCTAssertEqual(current.zoneDayCounts, [1, 1, 1, 1])
        XCTAssertEqual(current.dominantZoneIndex, 0) // 四区并列取最低
        XCTAssertEqual(current.medianDailyRate, 70)
        // 只有本周有记录，整周不足两周不比较
        XCTAssertNil(result.earliestFullWeekDominant)
        XCTAssertNil(result.latestFullWeekDominant)
        XCTAssertTrue(result.summaryLine.contains("暂不比较周间落区变化"))
    }

    func testZoneWeeklyCalendarEmpty() {
        let result = HeartRateZoneWeeklyCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(result.weeksWithData, 0)
        XCTAssertTrue(result.weeks.allSatisfy { $0.recordedDays == 0 && $0.medianDailyRate == nil })
        XCTAssertTrue(result.summaryLine.contains("没有可读取的日均心率"))
        XCTAssertTrue(result.weeks.last!.lineText(calendar: calendar)
            .contains("本周至今（12月14日起）：没有记录"))
    }

    // MARK: - 血氧周历与最近一夜对照

    func testOxygenWeeklyCalendarAndLatestNightDelta() {
        // 11月27日（20 天前）百分比形式 99；12月7日起一周 0.97/0.98/0.96
        //   → 中位数 97、最低日均 96；本周 0.95
        // 全部日均 [99, 97, 98, 96, 95] 中位数 97；最近一夜 0.94 → 94，
        //   比日均中位数低 3 个百分点
        let result = OxygenWeeklyCalendar.summarize(
            points: [point(daysAgo: 20, 99),
                     point(daysAgo: 10, 0.97), point(daysAgo: 9, 0.98),
                     point(daysAgo: 8, 0.96),
                     point(daysAgo: 0, 0.95)],
            latestNightOxygen: 0.94, now: now, calendar: calendar)
        XCTAssertEqual(result.recordedDays, 5)
        XCTAssertEqual(result.weeksWithData, 3)
        XCTAssertEqual(result.overallMedianDaily, 97)
        XCTAssertEqual(result.latestNight, 94)
        XCTAssertEqual(result.latestNightDeltaPoints, -3)
        let week = result.weeks[result.weeks.count - 2]
        XCTAssertEqual(week.medianDaily, 97)
        XCTAssertEqual(week.minDaily, 96)
        XCTAssertTrue(week.lineText(calendar: calendar)
            .contains("12月7日起一周：日均中位数 97% · 有记录 3 天 · 最低日均 96%"))
        XCTAssertTrue(result.summaryLine.contains("比日均中位数低 3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不冒充逐夜趋势"))
    }

    func testOxygenWeeklyCalendarNightOnlyAndEmpty() {
        // 无日均但有最近一夜：只报单次样本，不算差值
        let nightOnly = OxygenWeeklyCalendar.summarize(
            points: [], latestNightOxygen: 0.96,
            now: now, calendar: calendar)
        XCTAssertEqual(nightOnly.recordedDays, 0)
        XCTAssertEqual(nightOnly.latestNight, 96)
        XCTAssertNil(nightOnly.latestNightDeltaPoints)
        XCTAssertTrue(nightOnly.summaryLine.contains("没有可读取的血氧日均记录"))
        XCTAssertTrue(nightOnly.summaryLine.contains("最近一夜睡眠中最新样本 96%"))
        // 全空且夜样本无效（0）：明说没测或没同步，不填零
        let empty = OxygenWeeklyCalendar.summarize(
            points: [], latestNightOxygen: 0,
            now: now, calendar: calendar)
        XCTAssertNil(empty.latestNight)
        XCTAssertNil(empty.overallMedianDaily)
        XCTAssertTrue(empty.summaryLine.contains("没测或没同步"))
    }

    func testOxygenWeeklyCalendarFutureExcluded() {
        // 未来极端值与窗外旧值不进周历
        let result = OxygenWeeklyCalendar.summarize(
            points: [point(daysAgo: -1, 0.80), point(daysAgo: 90, 0.85),
                     point(daysAgo: 0, 0.97)],
            latestNightOxygen: nil, now: now, calendar: calendar)
        XCTAssertEqual(result.recordedDays, 1)
        XCTAssertEqual(result.overallMedianDaily, 97)
        XCTAssertTrue(result.summaryLine.contains("最近一夜没有睡眠窗内样本"))
    }
}
