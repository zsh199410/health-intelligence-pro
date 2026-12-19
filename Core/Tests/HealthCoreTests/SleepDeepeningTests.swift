import XCTest
@testable import HealthCore

final class SleepDeepeningTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day,
                                           hour: hour, minute: minute))!
    }

    /// 一夜主睡眠：醒来日 (month, day) 的 wake 时刻醒，前一晚 onset 入睡。
    private func night(month: Int, day: Int, onsetHour: Int = 23, onsetMinute: Int = 0,
                       wakeHour: Int = 7, wakeMinute: Int = 0) -> SleepInterval {
        let end = date(month, day, wakeHour, wakeMinute)
        var start = date(month, day, onsetHour, onsetMinute)
        if start >= end { start = calendar.date(byAdding: .day, value: -1, to: start)! }
        return SleepInterval(start: start, end: end, stage: .core)
    }

    // MARK: 月历多月切换

    func testMonthDateOffsetsAndClamp() {
        let now = date(12, 17)
        XCTAssertEqual(SleepDeepening.monthDate(offset: 0, from: now, calendar: calendar),
                       date(12, 1, 0))
        XCTAssertEqual(SleepDeepening.monthDate(offset: -1, from: now, calendar: calendar),
                       date(11, 1, 0))
        // 未来钳到本月，过远钳到往回 5 个月（2026-07-01）。
        XCTAssertEqual(SleepDeepening.monthDate(offset: 3, from: now, calendar: calendar),
                       date(12, 1, 0))
        XCTAssertEqual(SleepDeepening.monthDate(offset: -99, from: now, calendar: calendar),
                       date(7, 1, 0))
        XCTAssertTrue(SleepDeepening.canGoBack(offset: -4))
        XCTAssertFalse(SleepDeepening.canGoBack(offset: -5))
        XCTAssertTrue(SleepDeepening.canGoForward(offset: -1))
        XCTAssertFalse(SleepDeepening.canGoForward(offset: 0))
    }

    func testMonthSummaryExcludesAnomalousAndMissing() {
        // 2026 年 11 月：2 日 420、3 日 480、4 日 540、5 日 300 异常，其余无记录。
        let days = [
            SleepHistoryDay(date: date(11, 2), asleepMinutes: 420, isAnomalous: false),
            SleepHistoryDay(date: date(11, 3), asleepMinutes: 480, isAnomalous: false),
            SleepHistoryDay(date: date(11, 4), asleepMinutes: 540, isAnomalous: false),
            SleepHistoryDay(date: date(11, 5), asleepMinutes: 300, isAnomalous: true)
        ]
        let cells = SleepInsights.monthCells(monthContaining: date(11, 15),
                                             days: days, calendar: calendar)
        let summary = SleepDeepening.monthSummary(cells: cells, targetMinutes: 480)
        XCTAssertEqual(summary.recordedDays, 3)
        XCTAssertEqual(summary.anomalousDays, 1)
        XCTAssertEqual(summary.averageMinutes, 480)
        XCTAssertEqual(summary.shortestMinutes, 420)
        XCTAssertEqual(summary.longestMinutes, 540)
        XCTAssertEqual(summary.goalDays, 2)
        XCTAssertTrue(summary.summaryLine.contains("有记录 3 天"))
        XCTAssertTrue(summary.summaryLine.contains("2/3 天达到 8 小时目标"))
        XCTAssertTrue(summary.summaryLine.contains("另有 1 天数据异常"))
    }

    func testMonthSummaryEmptyAndNoTarget() {
        let cells = SleepInsights.monthCells(monthContaining: date(11, 15),
                                             days: [], calendar: calendar)
        let empty = SleepDeepening.monthSummary(cells: cells, targetMinutes: 480)
        XCTAssertEqual(empty.recordedDays, 0)
        XCTAssertNil(empty.averageMinutes)
        XCTAssertTrue(empty.summaryLine.contains("暂无睡眠记录"))

        let days = [SleepHistoryDay(date: date(11, 2), asleepMinutes: 450, isAnomalous: false)]
        let noTarget = SleepDeepening.monthSummary(
            cells: SleepInsights.monthCells(monthContaining: date(11, 15),
                                            days: days, calendar: calendar),
            targetMinutes: nil)
        XCTAssertEqual(noTarget.averageMinutes, 450)
        XCTAssertNil(noTarget.goalDays)
        XCTAssertFalse(noTarget.summaryLine.contains("达到"))
    }

    // MARK: 作息规律趋势

    func testRegularityTrendOnsetWakeShiftEarlier() {
        // now=12-16；前两周醒来日 11-18…12-01 入睡 23:00 醒 07:00，
        // 近两周 12-02…12-15 入睡 22:30 醒 06:45。
        var samples: [SleepInterval] = []
        for day in 18...30 { samples.append(night(month: 11, day: day)) }
        samples.append(night(month: 12, day: 1))
        for day in 2...15 {
            samples.append(night(month: 12, day: day, onsetHour: 22, onsetMinute: 30,
                                 wakeHour: 6, wakeMinute: 45))
        }
        let trend = SleepDeepening.regularityTrend(samples, endingAt: date(12, 16),
                                                   calendar: calendar)
        XCTAssertEqual(trend.priorNights, 14)
        XCTAssertEqual(trend.recentNights, 14)
        XCTAssertEqual(trend.onsetShiftMinutes ?? 0, -30, accuracy: 0.001)
        XCTAssertEqual(trend.wakeShiftMinutes ?? 0, -15, accuracy: 0.001)
        XCTAssertEqual(trend.onsetSpreadChange ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(trend.weeks.count, 4)
        XCTAssertEqual(trend.weeks[3].nights, 7)
        XCTAssertEqual(trend.weeks[3].typicalOnset ?? -1, 22 * 60 + 30, accuracy: 0.001)
        XCTAssertTrue(trend.summaryLine.contains("入睡比前两周提前约 30 分钟"))
        // 醒来差正好 15 分钟不算「接近」，报提前。
        XCTAssertTrue(trend.summaryLine.contains("醒来比前两周提前约 15 分钟"))
    }

    func testRegularityTrendSpreadNarrows() {
        // 前两周入睡在 22:00 / 00:00 间交替（散布约 120 分钟），
        // 近两周固定 23:00（散布 0）。
        var samples: [SleepInterval] = []
        let priorDays: [(Int, Int)] = (18...30).map { (11, $0) } + [(12, 1)]
        for (index, pair) in priorDays.enumerated() {
            if index % 2 == 0 {
                samples.append(night(month: pair.0, day: pair.1, onsetHour: 22))
            } else {
                samples.append(night(month: pair.0, day: pair.1, onsetHour: 0))
            }
        }
        for day in 2...15 { samples.append(night(month: 12, day: day)) }
        let trend = SleepDeepening.regularityTrend(samples, endingAt: date(12, 16),
                                                   calendar: calendar)
        XCTAssertEqual(trend.onsetSpreadChange ?? 0, -120, accuracy: 0.001)
        XCTAssertTrue(trend.summaryLine.contains("散布收窄约 120 分钟"))
    }

    func testRegularityTrendInsufficientAndWeekGate() {
        // 只有最近一周 5 夜：周典型可给（≥4），趋势不判（近两周 <7）。
        let samples = (11...15).map { night(month: 12, day: $0) }
        let trend = SleepDeepening.regularityTrend(samples, endingAt: date(12, 16),
                                                   calendar: calendar)
        XCTAssertEqual(trend.recentNights, 5)
        XCTAssertEqual(trend.priorNights, 0)
        XCTAssertNil(trend.onsetShiftMinutes)
        XCTAssertNil(trend.onsetSpreadChange)
        XCTAssertEqual(trend.weeks[3].nights, 5)
        XCTAssertEqual(trend.weeks[3].typicalOnset ?? -1, 23 * 60, accuracy: 0.001)
        XCTAssertEqual(trend.weeks[0].nights, 0)
        XCTAssertNil(trend.weeks[0].typicalOnset)
        XCTAssertTrue(trend.summaryLine.contains("记录不足不硬算"))
    }

    func testRegularityTrendExcludesTodayAndNap() {
        var samples = (11...15).map { night(month: 12, day: $0) }
        // 今天醒来的一夜不算完整日；午睡不算主睡眠。
        samples.append(night(month: 12, day: 16))
        samples.append(SleepInterval(start: date(12, 15, 13), end: date(12, 15, 14),
                                     stage: .core))
        let trend = SleepDeepening.regularityTrend(samples, endingAt: date(12, 16),
                                                   calendar: calendar)
        XCTAssertEqual(trend.recentNights, 5)
    }

    // MARK: 睡眠债恢复计划

    private func debt(_ minutes: Int) -> SleepInsights.SleepDebt {
        SleepInsights.SleepDebt(recordedDays: 7, debtMinutes: minutes,
                                surplusMinutes: 0,
                                tonightSuggestedMinutes: 480 + min(minutes, 60))
    }

    func testDebtPlanNone() {
        let plan = SleepDeepening.debtRecoveryPlan(debt: debt(0), targetMinutes: 480,
                                                   typicalOnset: 23 * 60)
        XCTAssertEqual(plan.level, .none)
        XCTAssertEqual(plan.perNightExtraMinutes, 0)
        XCTAssertEqual(plan.nightsToRecover, 0)
        XCTAssertEqual(plan.tonightMinutes, 480)
        XCTAssertTrue(plan.summaryLine.contains("没有累计短缺"))
        XCTAssertTrue(plan.lines.contains { $0.contains("不是医嘱") })
    }

    func testDebtPlanMild() {
        let plan = SleepDeepening.debtRecoveryPlan(debt: debt(90), targetMinutes: 480,
                                                   typicalOnset: nil)
        XCTAssertEqual(plan.level, .mild)
        XCTAssertEqual(plan.perNightExtraMinutes, 30)
        XCTAssertEqual(plan.nightsToRecover, 3)
        XCTAssertEqual(plan.tonightMinutes, 510)
        XCTAssertTrue(plan.summaryLine.contains("分 3 晚慢慢补"))
        XCTAssertFalse(plan.lines.contains { $0.contains("午睡") })
    }

    func testDebtPlanModerateWithOnset() {
        // 240 分钟 → 每晚 +45，ceil(240/45)=6 晚；典型入睡 23:00 提前到 22:15。
        let plan = SleepDeepening.debtRecoveryPlan(debt: debt(240), targetMinutes: 480,
                                                   typicalOnset: 23 * 60)
        XCTAssertEqual(plan.level, .moderate)
        XCTAssertEqual(plan.perNightExtraMinutes, 45)
        XCTAssertEqual(plan.nightsToRecover, 6)
        XCTAssertEqual(plan.tonightMinutes, 525)
        XCTAssertTrue(plan.lines.contains { $0.contains("22:15 前后熄灯") })
        XCTAssertTrue(plan.lines.contains { $0.contains("午睡 20–30 分钟") })
        XCTAssertFalse(plan.lines.contains { $0.contains("睡眠门诊") })
    }

    func testDebtPlanHighCapsAndRedFlag() {
        let plan = SleepDeepening.debtRecoveryPlan(debt: debt(600), targetMinutes: 480,
                                                   typicalOnset: 30)
        XCTAssertEqual(plan.level, .high)
        XCTAssertEqual(plan.perNightExtraMinutes, 60)
        XCTAssertEqual(plan.nightsToRecover, 10)
        XCTAssertEqual(plan.tonightMinutes, 540)
        // 典型入睡 00:30 提前 60 分钟跨午夜 → 23:30。
        XCTAssertTrue(plan.lines.contains { $0.contains("23:30 前后熄灯") })
        XCTAssertTrue(plan.lines.contains { $0.contains("建议到睡眠门诊评估") })
    }

    func testDebtPlanLevelBoundaries() {
        XCTAssertEqual(SleepDeepening.debtRecoveryPlan(
            debt: debt(120), targetMinutes: 480, typicalOnset: nil).level, .mild)
        XCTAssertEqual(SleepDeepening.debtRecoveryPlan(
            debt: debt(121), targetMinutes: 480, typicalOnset: nil).level, .moderate)
        XCTAssertEqual(SleepDeepening.debtRecoveryPlan(
            debt: debt(300), targetMinutes: 480, typicalOnset: nil).level, .moderate)
        XCTAssertEqual(SleepDeepening.debtRecoveryPlan(
            debt: debt(301), targetMinutes: 480, typicalOnset: nil).level, .high)
    }
}
