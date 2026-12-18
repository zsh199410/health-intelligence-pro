import XCTest
@testable import HealthCore

final class TodayDeepeningPhase5Tests: XCTestCase {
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

    // MARK: - 步数季节趋势

    func testStepsSeasonalTrendComparisons() {
        // 去年同季（2025 年冬）7 天各 6000 步，上一季（2026 年秋）
        // 7 天各 9000 步，本季 7 天各 8000 步；未来一条不计。
        var points: [TrendPoint] = []
        for day in 1...7 {
            points.append(point(year: 2025, month: 12, day: day, 6000))
            points.append(point(year: 2026, month: 9, day: day, 9000))
            points.append(point(year: 2026, month: 12, day: day, 8000))
        }
        points.append(point(year: 2026, month: 12, day: 19, 99999))
        let result = TodayDeepeningPhase5.stepsSeasonalTrend(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.seasons.map(\.recordedDays), [7, 0, 0, 7, 7])
        XCTAssertEqual(result.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(result.seasons.last?.medianDailySteps, 8000)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.seasons[1].lineText.contains("没有步数记录"))
        XCTAssertTrue(result.seasons.last?.lineText
            .contains("本季至今") ?? false)
        // 本季 8000 vs 上一季 9000 低约 1000 步，
        // vs 去年同季 6000 高约 2000 步。
        XCTAssertTrue(result.summaryLine.contains("与上一季比低约 1000 步"))
        XCTAssertTrue(result.summaryLine.contains("与去年同季比高约 2000 步"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testStepsSeasonalTrendInsufficientAndEmpty() {
        // 本季只有 2 天、上一季 7 天，两边不满 7 天不对照。
        var points = [point(year: 2026, month: 12, day: 1, 8000),
                      point(year: 2026, month: 12, day: 2, 8200)]
        for day in 1...7 {
            points.append(point(year: 2026, month: 9, day: day, 9000))
        }
        let sparse = TodayDeepeningPhase5.stepsSeasonalTrend(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(sparse.seasons.last?.recordedDays, 2)
        XCTAssertTrue(sparse.summaryLine
            .contains("与上一季比两边各满 7 天记录才对照，目前还不够"))
        XCTAssertTrue(sparse.summaryLine
            .contains("与去年同季比两边各满 7 天记录才对照，目前还不够"))

        let empty = TodayDeepeningPhase5.stepsSeasonalTrend(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.seasons.map(\.recordedDays), [0, 0, 0, 0, 0])
        XCTAssertNil(empty.seasons.last?.medianDailySteps)
        XCTAssertTrue(empty.summaryLine.contains("本季还没有可读取的步数记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }

    // MARK: - 能量年龄分布

    func testEnergyAgeDistributionBandsAndComparison() {
        // 年龄（天前）：近 7 天档 0/3/6 天前 400/500/600 千卡，
        // 中位数 500；7–29 档 7/29 天前 300/400，中位数 350；
        // 30–89 档 30/89 天前 200/300，中位数 250；
        // 90 天及以上档 90/100/120 天前 250/300/350，中位数 300。
        // 近 7 天 500 vs 90 天及以上前 300，高约 67%。
        let points = [
            point(year: 2026, month: 12, day: 18, 400),
            point(year: 2026, month: 12, day: 15, 500),
            point(year: 2026, month: 12, day: 12, 600),
            point(year: 2026, month: 12, day: 11, 300),
            point(year: 2026, month: 11, day: 19, 400),
            point(year: 2026, month: 11, day: 18, 200),
            point(year: 2026, month: 9, day: 20, 300),
            point(year: 2026, month: 9, day: 19, 250),
            point(year: 2026, month: 9, day: 9, 300),
            point(year: 2026, month: 8, day: 20, 350),
            point(year: 2026, month: 12, day: 19, 9999),
        ]
        let result = TodayDeepeningPhase5.energyAgeDistribution(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.bands.map(\.recordedDays), [3, 2, 2, 3])
        XCTAssertEqual(result.bands.map(\.medianDailyKcal),
                       [500, 350, 250, 300])
        XCTAssertEqual(result.bands.map(\.sharePercent), [30, 20, 20, 30])
        XCTAssertEqual(result.totalRecordedDays, 10)
        XCTAssertEqual(result.daysSinceLatest, 0)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.bands[0].lineText.contains("近 7 天"))
        XCTAssertTrue(result.bands[0].lineText.contains("占记录天数约 30%"))
        XCTAssertTrue(result.summaryLine.contains("最近一条是今天"))
        XCTAssertTrue(result.summaryLine
            .contains("近 7 天日中位数比 90 天及以上前高约 67%"))
        XCTAssertTrue(result.summaryLine.contains("档间差不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testEnergyAgeDistributionInsufficientAndEmpty() {
        // 只有近 7 天 1 条与 90 天及以上前 1 条，不对照；
        // 最近一条在 3 天前。
        let sparse = TodayDeepeningPhase5.energyAgeDistribution(
            points: [point(year: 2026, month: 12, day: 15, 500),
                     point(year: 2026, month: 9, day: 19, 300)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.bands.map(\.recordedDays), [1, 0, 0, 1])
        XCTAssertEqual(sparse.daysSinceLatest, 3)
        XCTAssertNil(sparse.bands[1].medianDailyKcal)
        XCTAssertTrue(sparse.bands[1].lineText.contains("没有活动能量记录"))
        XCTAssertTrue(sparse.summaryLine.contains("最近一条在 3 天前"))
        XCTAssertTrue(sparse.summaryLine
            .contains("近 7 天与 90 天及以上前各满 3 天才对照，目前还不够"))

        let empty = TodayDeepeningPhase5.energyAgeDistribution(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalRecordedDays, 0)
        XCTAssertNil(empty.daysSinceLatest)
        XCTAssertTrue(empty.summaryLine.contains("暂无可读取的活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
