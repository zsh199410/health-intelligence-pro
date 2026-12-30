import XCTest
@testable import HealthCore

final class TodayDeepeningPhase4Tests: XCTestCase {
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

    private func point(month: Int, day: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 12))!, value: value)
    }

    /// 上上周（11月30日起）200/250/300，中位数 250；
    /// 上周（12月7日起）300/400/500，中位数 400、合计 1200；
    /// 本周 12月14日 450、今天 100（同日 50 取最大），未来不计。
    private var energyPoints: [TrendPoint] {
        [point(month: 11, day: 30, 200), point(month: 12, day: 1, 250),
         point(month: 12, day: 2, 300),
         point(month: 12, day: 7, 300), point(month: 12, day: 8, 400),
         point(month: 12, day: 9, 500),
         point(month: 12, day: 14, 450),
         point(month: 12, day: 18, 50), point(month: 12, day: 18, 100),
         point(month: 12, day: 19, 9999)]
    }

    // MARK: - 能量周历

    func testEnergyWeeklyCalendarDeltaAndCurrentWeek() {
        let result = TodayDeepeningPhase4.energyWeeklyCalendar(
            points: energyPoints, goal: 400, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 8)
        // 最近整周日中位数 400 vs 此前整周 250，高约 60%。
        XCTAssertEqual(result.latestFullWeekDeltaPercent, 60)
        let latestFull = result.weeks[6]
        XCTAssertFalse(latestFull.isCurrentWeek)
        XCTAssertEqual(latestFull.recordedDays, 3)
        XCTAssertEqual(latestFull.totalKcal, 1200)
        XCTAssertEqual(latestFull.medianDailyKcal, 400)
        XCTAssertEqual(latestFull.maxDailyKcal, 500)
        XCTAssertEqual(latestFull.reachedGoalDays, 2)
        let current = result.weeks[7]
        XCTAssertTrue(current.isCurrentWeek)
        XCTAssertEqual(current.recordedDays, 2)
        XCTAssertEqual(current.totalKcal, 550)
        XCTAssertEqual(current.medianDailyKcal, 275)
        XCTAssertEqual(current.reachedGoalDays, 1)
        XCTAssertTrue(current.lineText(calendar: calendar)
            .contains("本周至今（12月14日起）"))
        XCTAssertTrue(current.lineText(calendar: calendar)
            .contains("本周还没过完，不与整周直接比"))
        XCTAssertTrue(result.summaryLine.contains("最近整周日中位数比此前整周高约 60%"))
        XCTAssertTrue(result.summaryLine.contains("无记录日不按零算"))
    }

    func testEnergyWeeklyCalendarInsufficientAndEmpty() {
        // 只有本周两天，整周不足不比较；无记录周不填零。
        let sparse = TodayDeepeningPhase4.energyWeeklyCalendar(
            points: [point(month: 12, day: 14, 450),
                     point(month: 12, day: 15, 300)],
            goal: 400, now: now, calendar: calendar)
        XCTAssertNil(sparse.latestFullWeekDeltaPercent)
        XCTAssertNil(sparse.weeks[0].totalKcal)
        XCTAssertTrue(sparse.weeks[0].lineText(calendar: calendar)
            .contains("没有活动能量记录（不填零，也不等于没活动）"))
        XCTAssertTrue(sparse.summaryLine.contains("先不比较周与周"))

        let empty = TodayDeepeningPhase4.energyWeeklyCalendar(
            points: [], goal: 400, now: now, calendar: calendar)
        XCTAssertNil(empty.latestFullWeekDeltaPercent)
        XCTAssertTrue(empty.summaryLine.contains("暂无活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("无记录不等于没活动"))
    }

    // MARK: - 活动日规律

    func testActivityDayPatternGapsAndStreak() {
        // 窗口内有记录 7 天（11月30日、12月1/2/7/8/9/14日），
        // 达到 400 的活动日 3 天（12月8/9/14日），间隔 1 与 5 天
        // 中位数 3，最长连续 2 天，距上一个活动日 4 天。
        let result = TodayDeepeningPhase4.activityDayPattern(
            points: energyPoints, goal: 400, now: now, calendar: calendar)
        XCTAssertEqual(result.windowDays, 56)
        XCTAssertEqual(result.recordedDays, 7)
        XCTAssertEqual(result.activeDays, 3)
        XCTAssertEqual(result.medianGapDays, 3)
        XCTAssertEqual(result.longestStreakDays, 2)
        XCTAssertEqual(result.daysSinceLastActive, 4)
        XCTAssertTrue(result.summaryLine.contains("其中 3 天达到参考目标"))
        XCTAssertTrue(result.summaryLine.contains("相邻活动日间隔中位数 3 天"))
        XCTAssertTrue(result.summaryLine.contains("不是正式锻炼记录"))
    }

    func testActivityDayPatternTodayReached() {
        // 今天已达到只影响距上次（0 天），不进窗口频次。
        let result = TodayDeepeningPhase4.activityDayPattern(
            points: [point(month: 12, day: 16, 500),
                     point(month: 12, day: 18, 600)],
            goal: 400, now: now, calendar: calendar)
        XCTAssertEqual(result.recordedDays, 1)
        XCTAssertEqual(result.activeDays, 1)
        XCTAssertNil(result.medianGapDays)
        XCTAssertEqual(result.longestStreakDays, 1)
        XCTAssertEqual(result.daysSinceLastActive, 0)
        XCTAssertTrue(result.summaryLine.contains("今天已达到参考目标"))
    }

    func testActivityDayPatternNoActiveInWindow() {
        // 窗口内有记录但无一天达到；上一个活动日在窗口外
        // （9月1日，距今 108 天）仍如实报距上次。
        let result = TodayDeepeningPhase4.activityDayPattern(
            points: [point(month: 9, day: 1, 500),
                     point(month: 12, day: 10, 100)],
            goal: 400, now: now, calendar: calendar)
        XCTAssertEqual(result.recordedDays, 1)
        XCTAssertEqual(result.activeDays, 0)
        XCTAssertEqual(result.longestStreakDays, 0)
        XCTAssertEqual(result.daysSinceLastActive, 108)
        XCTAssertTrue(result.summaryLine.contains("暂无一天达到参考目标"))
        XCTAssertTrue(result.summaryLine.contains("上一个活动日在 108 天前"))
        XCTAssertTrue(result.summaryLine.contains("没达到不等于没动"))
    }

    func testActivityDayPatternEmptyAndNoGoal() {
        let empty = TodayDeepeningPhase4.activityDayPattern(
            points: [], goal: 400, now: now, calendar: calendar)
        XCTAssertEqual(empty.recordedDays, 0)
        XCTAssertEqual(empty.activeDays, 0)
        XCTAssertNil(empty.daysSinceLastActive)
        XCTAssertTrue(empty.summaryLine.contains("暂无活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没记录不等于没活动"))

        let noGoal = TodayDeepeningPhase4.activityDayPattern(
            points: energyPoints, goal: 0, now: now, calendar: calendar)
        XCTAssertNil(noGoal.activeDays)
        XCTAssertTrue(noGoal.summaryLine.contains("参考目标未设置"))
    }
}
