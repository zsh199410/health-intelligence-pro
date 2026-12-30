import XCTest
@testable import HealthCore

final class ReportDeepeningPhase5Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour))!
    }

    /// 自某日起连续 days 天、每天一点。
    private func series(from start: Date, days: Int, value: Double)
        -> [WeeklyHealthSummary.DayValue] {
        (0..<days).map {
            .init(date: calendar.date(byAdding: .day, value: $0, to: start)!,
                  value: value)
        }
    }

    private func monthSeries(year: Int, month: Int, days: Int, value: Double)
        -> [WeeklyHealthSummary.DayValue] {
        series(from: date(year, month, 1), days: days, value: value)
    }

    // MARK: 完整度季节趋势

    func testSeasonalCompletenessComparison() {
        // 本季 2026 冬已走完 17 个完整日，四类全有（100%）；
        // 上一季 2026 秋 91 天四类各 46 天（约 51%）；
        // 去年同季 2025 冬 90 天四类各 45 天（50%）；春、夏暂无。
        func allCategories(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 12, 1), days: 17, value: value)
                + series(from: date(2026, 9, 1), days: 46, value: value)
                + series(from: date(2025, 12, 1), days: 45, value: value)
        }
        var steps = allCategories(8000)
        steps.append(.init(date: date(2026, 12, 19), value: 8000)) // 未来
        let trend = ReportDeepeningPhase5.completenessSeasonalTrend(
            .init(sleepHours: allCategories(7.5), steps: steps,
                  restingHeartRate: allCategories(60),
                  hrvSDNN: allCategories(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(trend.seasons.count, 5)
        XCTAssertEqual(trend.seasons.map(\.elapsedDays), [90, 92, 92, 91, 17])
        XCTAssertEqual(trend.seasons.map(\.coveragePercent),
                       [50, 0, 0, 51, 100])
        XCTAssertEqual(trend.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(trend.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(trend.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(trend.seasons.last?.recordedDays, 17)
        XCTAssertEqual(trend.futureExcluded, 1)
        XCTAssertTrue(trend.seasons[1].line.contains("暂无可读取记录"))
        XCTAssertTrue(trend.summaryLine.contains(
            "本季覆盖完整度 100%，比上一季（51%）高约 49 个百分点"))
        XCTAssertTrue(trend.summaryLine.contains(
            "比去年同季（50%）高约 50 个百分点"))
        XCTAssertTrue(trend.summaryLine.contains("不代表健康变好或变差"))
        XCTAssertTrue(trend.summaryLine.contains("1 条记录时间在未来"))
        XCTAssertTrue(trend.note.contains("不是健康分数"))
        XCTAssertTrue(trend.note.contains("覆盖低不等于不正常"))
    }

    func testSeasonalCompletenessCloseAndInsufficient() {
        // 本季 17 天四类各 9 天（约 53%），上一季约 51%，基本接近。
        func close(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 12, 1), days: 9, value: value)
                + series(from: date(2026, 9, 1), days: 46, value: value)
                + series(from: date(2025, 12, 1), days: 45, value: value)
        }
        let trend = ReportDeepeningPhase5.completenessSeasonalTrend(
            .init(sleepHours: close(7.5), steps: close(8000),
                  restingHeartRate: close(60), hrvSDNN: close(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(trend.seasons.last?.coveragePercent, 53)
        XCTAssertTrue(trend.summaryLine.contains("与上一季（51%）基本接近"))
        XCTAssertTrue(trend.summaryLine.contains("与去年同季（50%）基本接近"))

        // 12 月 5 日：本季只走完 4 个完整日，不对照。
        let early = ReportDeepeningPhase5.completenessSeasonalTrend(
            .init(steps: series(from: date(2026, 12, 1), days: 4, value: 8000)),
            now: date(2026, 12, 5), calendar: calendar)
        XCTAssertEqual(early.seasons.last?.elapsedDays, 4)
        XCTAssertTrue(early.summaryLine.contains("本季完整日还不足 14 天"))

        let empty = ReportDeepeningPhase5.completenessSeasonalTrend(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.seasons.map(\.coveragePercent), [0, 0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains("先不判断完整度季节趋势"))
        XCTAssertTrue(empty.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 归档年龄分布

    func testArchiveAgeDistribution() {
        // 最近 24 个完整月（2024-12 至 2026-11）。
        // 2026-11 三类各 20 天可归档（结束 17 天前）；
        // 2026-10 步数 3 天部分；2026-06 步数 2 天部分（结束 170 天前）；
        // 2025-12 三类各 20 天可归档（结束 351 天前）；
        // 2024-12 三类各 20 天可归档（结束 716 天前）；其余暂无。
        var steps = monthSeries(year: 2026, month: 11, days: 20, value: 8000)
        steps += monthSeries(year: 2026, month: 10, days: 3, value: 6000)
        steps += monthSeries(year: 2026, month: 6, days: 2, value: 5000)
        steps += monthSeries(year: 2025, month: 12, days: 20, value: 8000)
        steps += monthSeries(year: 2024, month: 12, days: 20, value: 8000)
        func readySeries(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            monthSeries(year: 2026, month: 11, days: 20, value: value)
                + monthSeries(year: 2025, month: 12, days: 20, value: value)
                + monthSeries(year: 2024, month: 12, days: 20, value: value)
        }
        let distribution = ReportDeepeningPhase5.archiveAgeDistribution(
            .init(sleepHours: readySeries(7.5), steps: steps,
                  restingHeartRate: readySeries(60)),
            now: now, calendar: calendar)
        XCTAssertEqual(distribution.monthCount, 24)
        XCTAssertEqual(distribution.bands.map(\.monthCount), [3, 3, 6, 12])
        XCTAssertEqual(distribution.bands.map(\.readyCount), [1, 0, 1, 1])
        XCTAssertEqual(distribution.bands.map(\.partialCount), [1, 1, 0, 0])
        XCTAssertEqual(distribution.bands.map(\.missingCount), [1, 2, 5, 11])
        XCTAssertEqual(distribution.bands.map(\.readyPercent),
                       [33, 0, 17, 8])
        XCTAssertEqual(distribution.readyCount, 3)
        XCTAssertEqual(distribution.mostRecentReadyTitle, "2026 年 11 月")
        XCTAssertEqual(distribution.mostRecentReadyAgeDays, 17)
        // 可归档结束年龄 17 / 351 / 716，中位数 351。
        XCTAssertEqual(distribution.readyMedianAgeDays, 351)
        XCTAssertTrue(distribution.bands[0].line.contains(
            "结束不到 90 天前：3 个完整月，1 个可归档（33%）"))
        XCTAssertTrue(distribution.summaryLine.contains(
            "最近 24 个完整月里 3 个可归档"))
        XCTAssertTrue(distribution.summaryLine.contains("结束于约 17 天前"))
        XCTAssertTrue(distribution.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(distribution.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(distribution.note.contains("可归档占比会被低估"))
    }

    func testArchiveAgeDistributionEmpty() {
        let distribution = ReportDeepeningPhase5.archiveAgeDistribution(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(distribution.monthCount, 24)
        XCTAssertEqual(distribution.bands.map(\.monthCount), [3, 3, 6, 12])
        XCTAssertEqual(distribution.readyCount, 0)
        XCTAssertNil(distribution.mostRecentReadyTitle)
        XCTAssertNil(distribution.mostRecentReadyAgeDays)
        XCTAssertNil(distribution.readyMedianAgeDays)
        XCTAssertTrue(distribution.summaryLine.contains("暂无可归档月份"))
        XCTAssertTrue(distribution.summaryLine.contains("暂无不等于正常"))
    }
}
