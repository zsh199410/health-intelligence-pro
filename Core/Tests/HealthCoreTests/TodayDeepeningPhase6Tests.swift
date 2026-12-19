import XCTest
@testable import HealthCore

final class TodayDeepeningPhase6Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五），本季为 2026 年冬。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(year: Int, month: Int, day: Int,
                       _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12))!, value: value)
    }

    // MARK: - 步数年龄分布

    func testStepsAgeDistributionBandsAndComparison() {
        // 年龄（天前）：近 7 天档 0/3/6 天前 8000/9000/10000 步，
        // 中位数 9000；7–29 档 7/29 天前 6000/7000，中位数 6500；
        // 30–89 档 30/89 天前 4000/5000，中位数 4500；
        // 90 天及以上档 90/100/120 天前 6000/7000/8000，中位数 7000。
        // 近 7 天 9000 vs 90 天及以上前 7000，高约 2000 步。
        let points = [
            point(year: 2026, month: 12, day: 18, 8000),
            point(year: 2026, month: 12, day: 15, 9000),
            point(year: 2026, month: 12, day: 12, 10000),
            point(year: 2026, month: 12, day: 11, 6000),
            point(year: 2026, month: 11, day: 19, 7000),
            point(year: 2026, month: 11, day: 18, 4000),
            point(year: 2026, month: 9, day: 20, 5000),
            point(year: 2026, month: 9, day: 19, 6000),
            point(year: 2026, month: 9, day: 9, 7000),
            point(year: 2026, month: 8, day: 20, 8000),
            point(year: 2026, month: 12, day: 19, 99999),
        ]
        let result = TodayDeepeningPhase6.stepsAgeDistribution(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.bands.map(\.recordedDays), [3, 2, 2, 3])
        XCTAssertEqual(result.bands.map(\.medianDailySteps),
                       [9000, 6500, 4500, 7000])
        XCTAssertEqual(result.bands.map(\.sharePercent), [30, 20, 20, 30])
        XCTAssertEqual(result.totalRecordedDays, 10)
        XCTAssertEqual(result.daysSinceLatest, 0)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.bands[0].lineText.contains("近 7 天"))
        XCTAssertTrue(result.bands[0].lineText.contains("占记录天数约 30%"))
        XCTAssertTrue(result.summaryLine.contains("最近一条是今天"))
        XCTAssertTrue(result.summaryLine
            .contains("近 7 天日中位数比 90 天及以上前高约 2000 步"))
        XCTAssertTrue(result.summaryLine.contains("档间差不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testStepsAgeDistributionInsufficientAndEmpty() {
        // 只有近 7 天 1 条与 90 天及以上前 1 条，不对照；
        // 最近一条在 3 天前。
        let sparse = TodayDeepeningPhase6.stepsAgeDistribution(
            points: [point(year: 2026, month: 12, day: 15, 9000),
                     point(year: 2026, month: 9, day: 19, 6000)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.bands.map(\.recordedDays), [1, 0, 0, 1])
        XCTAssertEqual(sparse.daysSinceLatest, 3)
        XCTAssertNil(sparse.bands[1].medianDailySteps)
        XCTAssertTrue(sparse.bands[1].lineText.contains("没有步数记录"))
        XCTAssertTrue(sparse.summaryLine.contains("最近一条在 3 天前"))
        XCTAssertTrue(sparse.summaryLine
            .contains("近 7 天与 90 天及以上前各满 3 天才对照，目前还不够"))

        let empty = TodayDeepeningPhase6.stepsAgeDistribution(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalRecordedDays, 0)
        XCTAssertNil(empty.daysSinceLatest)
        XCTAssertTrue(empty.summaryLine.contains("暂无可读取的步数记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }

    // MARK: - 能量季节趋势

    func testEnergySeasonalTrendComparisons() {
        // 去年同季（2025 年冬）7 天各 300 千卡，上一季（2026 年秋）
        // 7 天各 400 千卡，本季 7 天各 500 千卡；未来一条不计。
        var points: [TrendPoint] = []
        for day in 1...7 {
            points.append(point(year: 2025, month: 12, day: day, 300))
            points.append(point(year: 2026, month: 9, day: day, 400))
            points.append(point(year: 2026, month: 12, day: day, 500))
        }
        points.append(point(year: 2026, month: 12, day: 19, 9999))
        let result = TodayDeepeningPhase6.energySeasonalTrend(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.seasons.map(\.recordedDays), [7, 0, 0, 7, 7])
        XCTAssertEqual(result.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(result.seasons.last?.medianDailyKcal, 500)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.seasons[1].lineText.contains("没有活动能量记录"))
        XCTAssertTrue(result.seasons.last?.lineText
            .contains("本季至今") ?? false)
        // 本季 500 vs 上一季 400 高约 25%，
        // vs 去年同季 300 高约 67%（200/300≈66.7%）。
        XCTAssertTrue(result.summaryLine.contains("与上一季比高约 25%"))
        XCTAssertTrue(result.summaryLine.contains("与去年同季比高约 67%"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testEnergySeasonalTrendInsufficientAndEmpty() {
        // 本季只有 2 天、上一季 7 天，两边不满 7 天不对照。
        var points = [point(year: 2026, month: 12, day: 1, 500),
                      point(year: 2026, month: 12, day: 2, 520)]
        for day in 1...7 {
            points.append(point(year: 2026, month: 9, day: day, 400))
        }
        let sparse = TodayDeepeningPhase6.energySeasonalTrend(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(sparse.seasons.last?.recordedDays, 2)
        XCTAssertTrue(sparse.summaryLine
            .contains("与上一季比两边各满 7 天记录才对照，目前还不够"))
        XCTAssertTrue(sparse.summaryLine
            .contains("与去年同季比两边各满 7 天记录才对照，目前还不够"))

        let empty = TodayDeepeningPhase6.energySeasonalTrend(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.seasons.map(\.recordedDays), [0, 0, 0, 0, 0])
        XCTAssertNil(empty.seasons.last?.medianDailyKcal)
        XCTAssertTrue(empty.summaryLine.contains("本季还没有可读取的活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
