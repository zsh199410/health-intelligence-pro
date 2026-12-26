import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase5Tests: XCTestCase {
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

    // MARK: 导出季节趋势（now = 2026-12-18 周五 12 时）

    func testExportSeasonalTrendCountsAndComparison() {
        // 2025冬 3 次 3 天 / 90 天；春、夏无；秋 3 次 3 天 / 91 天；
        // 本季冬 4 次 4 天 / 已走完 18 天。占比 22% 对上一季与
        // 去年同季都高约 19 个百分点；1 条未来排除。
        let dates = [
            date(2025, 12, 10), date(2025, 12, 20), date(2026, 1, 15),
            date(2026, 9, 10), date(2026, 10, 1), date(2026, 11, 1),
            date(2026, 12, 1), date(2026, 12, 5),
            date(2026, 12, 15), date(2026, 12, 18),
            date(2026, 12, 25)
        ]
        let result = SettingsDeepeningPhase5.exportSeasonalTrend(
            exportDates: dates, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.seasons.map(\.exportCount), [3, 0, 0, 3, 4])
        XCTAssertEqual(result.seasons.map(\.exportedDays), [3, 0, 0, 3, 4])
        XCTAssertEqual(result.seasons.map(\.elapsedDays), [90, 92, 92, 91, 18])
        XCTAssertEqual(result.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.seasons[1].lineText.contains("没有导出记录"))
        XCTAssertTrue(result.seasons.last?.lineText.contains(
            "导出 4 次、记了 4 天，占已走完 18 天的 22%") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "本季与上一季比：导出天数占比高约 19 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "本季与去年同季比：导出天数占比高约 19 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testExportSeasonalTrendInsufficientAndEmpty() {
        // 本季只有 1 天导出，两边都不能比。
        let sparse = SettingsDeepeningPhase5.exportSeasonalTrend(
            exportDates: [date(2026, 12, 15)],
            now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(sparse.seasons.map(\.exportCount), [0, 0, 0, 0, 1])
        XCTAssertTrue(sparse.summaryLine.contains(
            "本季与上一季导出天数还少，先不比较"))
        XCTAssertTrue(sparse.summaryLine.contains(
            "本季与去年同季导出天数还少，先不比较"))

        let empty = SettingsDeepeningPhase5.exportSeasonalTrend(
            exportDates: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.seasons.count, 5)
        XCTAssertEqual(empty.seasons.map(\.exportCount), [0, 0, 0, 0, 0])
        XCTAssertEqual(empty.futureExcluded, 0)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于当时没导出过"))
    }

    // MARK: 覆盖年龄分布

    func testCoverageAgeDistributionBuckets() {
        // 9 项：年龄 0/6 天（近 7 天 2 项）、7/29 天（7–29 天 2 项）、
        // 30/89 天（30–89 天 2 项）、90 天（90 天及以上 1 项）、
        // 暂无 1 项、读取失败 1 项；年龄中位数 29 天，
        // 近 7 天占比 2/7 约 29%，最久没更新 90 天。
        let catalog = (1...9).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 18), "m2": date(2026, 12, 12),
                "m3": date(2026, 12, 11), "m4": date(2026, 11, 19),
                "m5": date(2026, 11, 18), "m6": date(2026, 9, 20),
                "m7": date(2026, 9, 19), "m9": date(2026, 12, 18)
            ],
            failedIDs: ["m9"],
            now: date(2026, 12, 18))
        let result = SettingsDeepeningPhase5.coverageAgeDistribution(
            coverage: coverage, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.totalCount, 9)
        XCTAssertEqual(result.recordedCount, 7)
        XCTAssertEqual(result.bucketCounts, [2, 2, 2, 1])
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertEqual(result.medianAgeDays ?? 0, 29, accuracy: 0.001)
        XCTAssertEqual(result.freshShare ?? 0, 2.0 / 7.0, accuracy: 0.001)
        XCTAssertEqual(result.oldestName, "指标7")
        XCTAssertEqual(result.oldestAgeDays, 90)
        XCTAssertEqual(result.rows.first?.name, "指标1")
        XCTAssertEqual(result.rows.last?.name, "指标9")
        XCTAssertEqual(result.rows.last?.isReadFailed, true)
        XCTAssertTrue(result.detailLine.contains("近 7 天 2 项"))
        XCTAssertTrue(result.detailLine.contains("90 天及以上没更新 1 项"))
        XCTAssertTrue(result.detailLine.contains("年龄中位数约 29 天"))
        XCTAssertTrue(result.detailLine.contains("近 7 天有记录的占 29%"))
        XCTAssertTrue(result.detailLine.contains("最久没更新的是指标7"))
        XCTAssertTrue(result.detailLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.detailLine.contains("没有记录不等于测量正常"))
    }

    func testCoverageAgeDistributionFreshAndEmpty() {
        // 3 项年龄 0/1/3 天，全在近 7 天，中位数 1 天，不点名最久。
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 18), "m2": date(2026, 12, 17),
                "m3": date(2026, 12, 15)
            ],
            failedIDs: [],
            now: date(2026, 12, 18))
        let fresh = SettingsDeepeningPhase5.coverageAgeDistribution(
            coverage: coverage, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(fresh.bucketCounts, [3, 0, 0, 0])
        XCTAssertEqual(fresh.medianAgeDays ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(fresh.freshShare ?? 0, 1, accuracy: 0.001)
        XCTAssertFalse(fresh.detailLine.contains("最久没更新"))

        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18))
        let empty = SettingsDeepeningPhase5.coverageAgeDistribution(
            coverage: emptyCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.bucketCounts, [0, 0, 0, 0])
        XCTAssertNil(empty.medianAgeDays)
        XCTAssertNil(empty.freshShare)
        XCTAssertTrue(empty.detailLine.contains("指标目录为空"))

        // 全暂无/失败：不进年龄档，不给中位数。
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18))
        let none = SettingsDeepeningPhase5.coverageAgeDistribution(
            coverage: noneCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(none.recordedCount, 0)
        XCTAssertEqual(none.bucketCounts, [0, 0, 0, 0])
        XCTAssertEqual(none.noRecordCount, 2)
        XCTAssertEqual(none.readFailedCount, 1)
        XCTAssertNil(none.medianAgeDays)
        XCTAssertTrue(none.detailLine.contains("都没有可用的最近记录"))
    }
}
