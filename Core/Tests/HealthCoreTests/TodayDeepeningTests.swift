import XCTest
@testable import HealthCore

final class TodayDeepeningTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    // MARK: 目标进度

    func testGoalProgressPartial() {
        let progress = TodayDeepening.goalProgress(title: "步数", value: 6000,
                                                   goal: 8000, unit: "步")
        XCTAssertEqual(progress.fraction ?? 0, 0.75, accuracy: 0.0001)
        XCTAssertEqual(progress.percent, 75)
        XCTAssertFalse(progress.reached)
        XCTAssertEqual(progress.remaining, 2000)
        XCTAssertNil(progress.overBy)
        XCTAssertTrue(progress.detailLine.contains("还差 2000 步"))
    }

    func testGoalProgressReachedAndOver() {
        let exact = TodayDeepening.goalProgress(title: "活动能量", value: 400,
                                                goal: 400, unit: "千卡")
        XCTAssertTrue(exact.reached)
        XCTAssertNil(exact.overBy)
        XCTAssertTrue(exact.detailLine.contains("刚好达成"))

        let over = TodayDeepening.goalProgress(title: "步数", value: 10000,
                                               goal: 8000, unit: "步")
        XCTAssertEqual(over.fraction, 1)
        XCTAssertEqual(over.percent, 125)
        XCTAssertEqual(over.overBy, 2000)
        XCTAssertTrue(over.detailLine.contains("超出 2000 步"))
    }

    func testGoalProgressMissingAndInvalid() {
        let missing = TodayDeepening.goalProgress(title: "睡眠", value: nil,
                                                  goal: 480, unit: "分钟")
        XCTAssertNil(missing.fraction)
        XCTAssertTrue(missing.detailLine.contains("暂无记录"))

        let negative = TodayDeepening.goalProgress(title: "步数", value: -5,
                                                   goal: 8000, unit: "步")
        XCTAssertNil(negative.fraction)

        let zeroGoal = TodayDeepening.goalProgress(title: "步数", value: 100,
                                                   goal: 0, unit: "步")
        XCTAssertNil(zeroGoal.fraction)
        XCTAssertTrue(zeroGoal.detailLine.contains("未设置"))
    }

    func testTodayGoalsUseExistingReferenceGoals() {
        let goals = TodayDeepening.todayGoals(sleepMinutes: 420, steps: 8000,
                                              activeEnergy: nil)
        XCTAssertEqual(goals.map(\.goal), [480, 8000, 400])
        XCTAssertEqual(goals[0].remaining, 60)
        XCTAssertTrue(goals[1].reached)
        XCTAssertNil(goals[2].fraction)
    }

    // MARK: 周活动对比（now = 2026-12-17 中午，今天不计）

    func testWeeklyComparisonUp() {
        // 近7完整日 12-10..12-16 各 9000；前7日 12-03..12-09 各 6000。
        var points = (10...16).map { TrendPoint(recordedAt: date(12, $0), value: 9000) }
        points += (3...9).map { TrendPoint(recordedAt: date(12, $0), value: 6000) }
        // 今天与未来点不计，同日小点不覆盖最大值。
        points.append(TrendPoint(recordedAt: date(12, 17), value: 100))
        points.append(TrendPoint(recordedAt: date(12, 20), value: 99999))
        points.append(TrendPoint(recordedAt: date(12, 16, 8), value: 100))
        let result = TodayDeepening.weeklyComparison(points: points, unit: "步",
                                                     now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.recentDays, 7)
        XCTAssertEqual(result.priorDays, 7)
        XCTAssertEqual(result.recentAverage, 9000)
        XCTAssertEqual(result.priorAverage, 6000)
        XCTAssertEqual(result.deltaPercent, 50)
        XCTAssertTrue(result.summaryLine.contains("比前一周多 50%"))
    }

    func testWeeklyComparisonMissingDaysNotZero() {
        // 近窗只有 3 天有记录（各 9000），无记录日不按零拉低日均。
        var points = [14, 15, 16].map { TrendPoint(recordedAt: date(12, $0), value: 9000) }
        points += [7, 8, 9].map { TrendPoint(recordedAt: date(12, $0), value: 9000) }
        let result = TodayDeepening.weeklyComparison(points: points, unit: "步",
                                                     now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.recentAverage, 9000)
        XCTAssertEqual(result.deltaPercent, 0)
        XCTAssertTrue(result.summaryLine.contains("基本持平"))
    }

    func testWeeklyComparisonInsufficient() {
        let points = [15, 16].map { TrendPoint(recordedAt: date(12, $0), value: 9000) }
        let result = TodayDeepening.weeklyComparison(points: points, unit: "步",
                                                     now: date(12, 17), calendar: calendar)
        XCTAssertNil(result.deltaPercent)
        XCTAssertTrue(result.summaryLine.contains("先不下对比结论"))
    }

    // MARK: 体征新鲜度总览（now = 2026-12-17 12:00）

    func testFreshnessOverviewBuckets() {
        let now = date(12, 17, 12)
        let overview = TodayDeepening.freshnessOverview(entries: [
            (title: "静息心率", recordedAt: date(12, 17, 9)),    // 3 小时前
            (title: "HRV", recordedAt: date(12, 14, 12)),        // 3 天前
            (title: "血氧", recordedAt: nil),
            (title: "呼吸频率", recordedAt: date(12, 18, 12)),    // 未来
        ], now: now)
        XCTAssertEqual(overview.items.map(\.bucket), [.recent, .old, .missing, .future])
        XCTAssertEqual(overview.recentCount, 1)
        XCTAssertEqual(overview.oldCount, 2)
        XCTAssertEqual(overview.missingCount, 1)
        XCTAssertEqual(overview.items[0].ageLine, "3 小时前")
        XCTAssertEqual(overview.items[1].ageLine, "3 天前")
        XCTAssertTrue(overview.summaryLine.contains("4 项里 1 项是 24 小时内记录"))
    }

    func testFreshnessOverviewAllMissingAndBoundary() {
        let now = date(12, 17, 12)
        let allMissing = TodayDeepening.freshnessOverview(
            entries: [(title: "HRV", recordedAt: nil)], now: now)
        XCTAssertTrue(allMissing.summaryLine.contains("无记录不等于正常"))

        // 恰好 24 小时算近期。
        let boundary = TodayDeepening.freshnessOverview(
            entries: [(title: "HRV", recordedAt: date(12, 16, 12))], now: now)
        XCTAssertEqual(boundary.items[0].bucket, .recent)
        XCTAssertEqual(boundary.items[0].ageLine, "1 天前")
    }
}
