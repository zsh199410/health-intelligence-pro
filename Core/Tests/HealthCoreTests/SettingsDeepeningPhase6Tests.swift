import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase6Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour))!
    }

    // MARK: 导出年龄分布（now = 2026-12-18 周五 12 时）

    func testExportAgeDistributionBuckets() {
        // 年龄 0/3 天（近 7 天 2 次）、13/28 天（7–29 天 2 次）、
        // 78 天（30–89 天 1 次）、139/342 天（90 天及以上 2 次）；
        // 中位数 28 天，近 30 天 4/7 约 57%，最近一次今天，
        // 1 条未来排除。
        let dates = [
            date(2026, 12, 18), date(2026, 12, 15), date(2026, 12, 5),
            date(2026, 11, 20), date(2026, 10, 1), date(2026, 8, 1),
            date(2026, 1, 10), date(2026, 12, 25)
        ]
        let result = SettingsDeepeningPhase6.exportAgeDistribution(
            exportDates: dates, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.bucketCounts, [2, 2, 1, 2])
        XCTAssertEqual(result.bucketShares[0] ?? 0, 2.0 / 7.0, accuracy: 0.001)
        XCTAssertEqual(result.bucketShares[2] ?? 0, 1.0 / 7.0, accuracy: 0.001)
        XCTAssertEqual(result.medianAgeDays ?? 0, 28, accuracy: 0.001)
        XCTAssertEqual(result.latestAgeDays, 0)
        XCTAssertEqual(result.recent30Share ?? 0, 4.0 / 7.0, accuracy: 0.001)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.detailLine.contains("近 7 天 2 次"))
        XCTAssertTrue(result.detailLine.contains("90 天及以上前 2 次"))
        XCTAssertTrue(result.detailLine.contains("年龄中位数约 28 天"))
        XCTAssertTrue(result.detailLine.contains("近 30 天导出的占 57%"))
        XCTAssertTrue(result.detailLine.contains("最近一次导出是今天"))
        XCTAssertTrue(result.detailLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.detailLine.contains("不等于完整备份"))
        XCTAssertTrue(result.detailLine.contains("1 条记录时间在未来"))
    }

    func testExportAgeDistributionBoundariesAndEmpty() {
        // 边界年龄 6/7/29/30/89/90 天分档 [1,2,2,1]，
        // 中位数 29.5 天，最近一次 6 天前。
        let dates = [
            date(2026, 12, 12), date(2026, 12, 11), date(2026, 11, 19),
            date(2026, 11, 18), date(2026, 9, 20), date(2026, 9, 19)
        ]
        let result = SettingsDeepeningPhase6.exportAgeDistribution(
            exportDates: dates, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.bucketCounts, [1, 2, 2, 1])
        XCTAssertEqual(result.medianAgeDays ?? 0, 29.5, accuracy: 0.001)
        XCTAssertEqual(result.latestAgeDays, 6)
        XCTAssertTrue(result.detailLine.contains("年龄中位数约 29.5 天"))
        XCTAssertTrue(result.detailLine.contains("最近一次导出是 6 天前"))

        let empty = SettingsDeepeningPhase6.exportAgeDistribution(
            exportDates: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.bucketCounts, [0, 0, 0, 0])
        XCTAssertNil(empty.medianAgeDays)
        XCTAssertNil(empty.latestAgeDays)
        XCTAssertNil(empty.recent30Share)
        XCTAssertTrue(empty.detailLine.contains("还没有可用的导出记录"))
        XCTAssertTrue(empty.detailLine.contains("没有记录不等于没导出过"))
    }

    // MARK: 覆盖季节趋势（最近记录落季）

    func testCoverageSeasonalTrendCounts() {
        // 9 项：本季冬 2 项（12/18、12/5）、秋 2 项（11/20、10/1）、
        // 夏 1 项（8/1）、2025冬 1 项（2026/1/10）、
        // 早于窗口 1 项（2025/1/10）、暂无 1 项、读取失败 1 项；
        // 有记录 7 项，本季占 2/7 约 29%。
        let catalog = (1...9).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 18), "m2": date(2026, 12, 5),
                "m3": date(2026, 11, 20), "m4": date(2026, 10, 1),
                "m5": date(2026, 8, 1), "m6": date(2026, 1, 10),
                "m7": date(2025, 1, 10), "m9": date(2026, 12, 18)
            ],
            failedIDs: ["m9"],
            now: date(2026, 12, 18))
        let result = SettingsDeepeningPhase6.coverageSeasonalTrend(
            coverage: coverage, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.seasons.map(\.metricCount), [1, 0, 1, 2, 2])
        XCTAssertEqual(result.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(result.totalCount, 9)
        XCTAssertEqual(result.recordedCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertEqual(result.seasons.last?.shareOfRecorded ?? 0,
                       2.0 / 7.0, accuracy: 0.001)
        XCTAssertTrue(result.seasons[1].lineText.contains(
            "没有指标的最近记录停在这一季"))
        XCTAssertTrue(result.seasons.last?.lineText.contains(
            "2 项指标的最近记录停在这一季，占有记录指标的 29%") ?? false)
        XCTAssertTrue(result.summaryLine.contains("2 项的最近记录停在本季"))
        XCTAssertTrue(result.summaryLine.contains("1 项的最近记录早于这五季窗口"))
        XCTAssertTrue(result.summaryLine.contains("不能倒推过去各季"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains("没有记录不等于测量正常"))
    }

    func testCoverageSeasonalTrendEmptyAndNone() {
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18))
        let empty = SettingsDeepeningPhase6.coverageSeasonalTrend(
            coverage: emptyCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.seasons.count, 5)
        XCTAssertEqual(empty.seasons.map(\.metricCount), [0, 0, 0, 0, 0])
        XCTAssertEqual(empty.recordedCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))

        // 全暂无/失败：不进落季，不给占比。
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18))
        let none = SettingsDeepeningPhase6.coverageSeasonalTrend(
            coverage: noneCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(none.recordedCount, 0)
        XCTAssertEqual(none.seasons.map(\.metricCount), [0, 0, 0, 0, 0])
        XCTAssertNil(none.seasons.last?.shareOfRecorded)
        XCTAssertEqual(none.noRecordCount, 2)
        XCTAssertEqual(none.readFailedCount, 1)
        XCTAssertTrue(none.summaryLine.contains("都没有可用的最近记录"))
    }
}
