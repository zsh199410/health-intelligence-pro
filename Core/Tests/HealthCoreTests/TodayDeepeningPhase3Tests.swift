import XCTest
@testable import HealthCore

final class TodayDeepeningPhase3Tests: XCTestCase {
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

    private func date(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day,
                                           hour: hour))!
    }

    private func hour(_ day: Int, _ hour: Int,
                      steps: Double? = nil, energy: Double? = nil) -> StressHourInput {
        StressHourInput(hourStart: date(day, hour), hrvMedian: nil,
                        heartRateMedian: nil, steps: steps,
                        activeEnergyKcal: energy)
    }

    // MARK: - 活动时段分布

    func testActivityDistributionPeakAfternoonHalf() {
        // 最近24小时：凌晨 50+50=100 步、上午 2000+1000=3000、
        // 下午 3000+1000=4000、晚上 900，总量 8000。
        // 占比：凌晨 1%、上午 38%（37.5 四舍五入）、下午 50%、晚上 11%。
        let hours = [
            hour(18, 1, steps: 50, energy: 2), hour(18, 3, steps: 50, energy: 2),
            hour(18, 8, steps: 2000, energy: 80), hour(18, 10, steps: 1000, energy: 40),
            hour(17, 14, steps: 3000, energy: 120), hour(17, 16, steps: 1000, energy: 40),
            hour(17, 20, steps: 900, energy: 30),
            // 未来小时不计。
            hour(18, 15, steps: 9999, energy: 999),
        ]
        let result = TodayDeepeningPhase3.activityDistribution(
            hours: hours, now: now, calendar: calendar)
        XCTAssertEqual(result.periods.count, 4)
        XCTAssertEqual(result.recordedHours, 7)
        XCTAssertEqual(result.totalSteps, 8000)
        XCTAssertEqual(result.periods[0].stepsTotal, 100)
        XCTAssertEqual(result.periods[0].activeHours, 0)
        XCTAssertEqual(result.periods[1].stepsSharePercent, 38)
        XCTAssertEqual(result.periods[2].stepsTotal, 4000)
        XCTAssertEqual(result.periods[2].activeHours, 2)
        XCTAssertEqual(result.peakPeriodName, "下午")
        XCTAssertEqual(result.peakSharePercent, 50)
        XCTAssertTrue(result.summaryLine.contains("步数过半集中在下午（占 50%）"))
        XCTAssertTrue(result.summaryLine.contains("没记录的时段不等于没活动"))
    }

    func testActivityDistributionDispersedAndMissingPeriod() {
        // 三段各 1000 步、晚上无记录：占比各 33%，比较分散。
        let hours = [
            hour(18, 2, steps: 1000, energy: 40),
            hour(18, 9, steps: 1000, energy: 40),
            hour(17, 15, steps: 1000, energy: 40),
        ]
        let result = TodayDeepeningPhase3.activityDistribution(
            hours: hours, now: now, calendar: calendar)
        XCTAssertEqual(result.totalSteps, 3000)
        XCTAssertEqual(result.peakSharePercent, 33)
        XCTAssertNil(result.periods[3].stepsTotal)
        XCTAssertTrue(result.summaryLine.contains("晚上无记录"))
        XCTAssertTrue(result.summaryLine.contains("各时段步数比较分散"))
    }

    func testActivityDistributionEmptyAndZeroSteps() {
        let empty = TodayDeepeningPhase3.activityDistribution(
            hours: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.recordedHours, 0)
        XCTAssertNil(empty.totalSteps)
        XCTAssertNil(empty.peakPeriodName)
        XCTAssertTrue(empty.summaryLine.contains("没记录不等于没活动"))

        // 有记录但步数总量为零：不判断集中时段，不把零当分布。
        let zero = TodayDeepeningPhase3.activityDistribution(
            hours: [hour(18, 8, steps: 0, energy: 0)], now: now, calendar: calendar)
        XCTAssertEqual(zero.totalSteps, 0)
        XCTAssertNil(zero.peakPeriodName)
        XCTAssertTrue(zero.summaryLine.contains("暂不判断活动集中在哪个时段"))
    }

    // MARK: - 步数周历

    func testStepsWeeklyCalendarDeltaAndCurrentWeek() {
        // 8 周自 10 月 26 日（周一）起，本周 12 月 14 日起。
        // 此前整周（11月30日起）：5000/6000/7000，中位数 6000。
        // 最近整周（12月7日起）：6000/6600/7200，中位数 6600，高约 10%。
        // 本周：12-14 9000、12-15 3000（同日小点 100 不覆盖最大值）、
        // 12-18 今天 4000，中位数 4000、合计 16000、1 天达 8000 目标。
        let points: [TrendPoint] = [
            TrendPoint(recordedAt: calendar.date(from: DateComponents(
                year: 2026, month: 11, day: 30, hour: 12))!, value: 5000),
            TrendPoint(recordedAt: date(1), value: 6000),
            TrendPoint(recordedAt: date(2), value: 7000),
            TrendPoint(recordedAt: date(7), value: 6000),
            TrendPoint(recordedAt: date(8), value: 6600),
            TrendPoint(recordedAt: date(9), value: 7200),
            TrendPoint(recordedAt: date(14), value: 9000),
            TrendPoint(recordedAt: date(15, 8), value: 100),
            TrendPoint(recordedAt: date(15), value: 3000),
            TrendPoint(recordedAt: date(18), value: 4000),
            // 未来点不计。
            TrendPoint(recordedAt: date(20), value: 20000),
        ]
        let result = TodayDeepeningPhase3.stepsWeeklyCalendar(
            points: points, goal: 8000, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 8)
        XCTAssertEqual(result.weeks[0].recordedDays, 0)
        XCTAssertNil(result.weeks[0].totalSteps)
        XCTAssertTrue(result.weeks[0].lineText(calendar: calendar)
            .contains("没有步数记录"))
        let latestFull = result.weeks[6]
        XCTAssertFalse(latestFull.isCurrentWeek)
        XCTAssertEqual(latestFull.recordedDays, 3)
        XCTAssertEqual(latestFull.medianDailySteps, 6600)
        XCTAssertEqual(latestFull.totalSteps, 19800)
        XCTAssertEqual(latestFull.reachedGoalDays, 0)
        let current = result.weeks[7]
        XCTAssertTrue(current.isCurrentWeek)
        XCTAssertEqual(current.recordedDays, 3)
        XCTAssertEqual(current.medianDailySteps, 4000)
        XCTAssertEqual(current.totalSteps, 16000)
        XCTAssertEqual(current.maxDailySteps, 9000)
        XCTAssertEqual(current.reachedGoalDays, 1)
        XCTAssertTrue(current.lineText(calendar: calendar)
            .contains("本周至今（12月14日起）"))
        XCTAssertEqual(result.latestFullWeekDeltaPercent, 10)
        XCTAssertTrue(result.summaryLine.contains("高约 10%"))
        XCTAssertTrue(result.summaryLine.contains("本周未过完不与整周直接比"))
    }

    func testStepsWeeklyCalendarInsufficientFullWeeks() {
        // 最近整周只有 2 天记录，不足 3 天不比较。
        let points = [
            TrendPoint(recordedAt: date(7), value: 6000),
            TrendPoint(recordedAt: date(8), value: 6600),
            TrendPoint(recordedAt: date(1), value: 5000),
            TrendPoint(recordedAt: date(2), value: 6000),
            TrendPoint(recordedAt: date(3), value: 7000),
        ]
        let result = TodayDeepeningPhase3.stepsWeeklyCalendar(
            points: points, goal: 8000, now: now, calendar: calendar)
        XCTAssertNil(result.latestFullWeekDeltaPercent)
        XCTAssertTrue(result.summaryLine.contains("先不比较周与周"))
    }

    func testStepsWeeklyCalendarEmpty() {
        let result = TodayDeepeningPhase3.stepsWeeklyCalendar(
            points: [], goal: 8000, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 8)
        XCTAssertTrue(result.weeks.allSatisfy { $0.recordedDays == 0 })
        XCTAssertNil(result.latestFullWeekDeltaPercent)
        XCTAssertTrue(result.summaryLine.contains("无记录不等于没走动"))
    }
}
