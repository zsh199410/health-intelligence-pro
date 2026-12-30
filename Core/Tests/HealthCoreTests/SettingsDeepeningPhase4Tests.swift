import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase4Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    // MARK: 备份新鲜度趋势（now = 2026-12-18 周五 12 时）

    func testBackupFreshnessRegularRhythm() {
        // 5 次导出每 14 天一次：10/20、11/3、11/17、12/1、12/15。
        // 年龄 59/45/31/17/3 天，近 30 天 2 次、此前 30 天 3 次。
        let dates = [date(10, 20), date(11, 3), date(11, 17),
                     date(12, 1), date(12, 15)]
        let result = SettingsDeepeningPhase4.backupFreshnessTrend(
            exportDates: dates, now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.totalCount, 5)
        XCTAssertEqual(result.daysSinceLastExport, 3)
        XCTAssertEqual(result.last30DaysCount, 2)
        XCTAssertEqual(result.prior30DaysCount, 3)
        XCTAssertEqual(result.medianIntervalDays ?? 0, 14, accuracy: 0.001)
        XCTAssertEqual(result.longestGapDays, 14)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertFalse(result.needsAttention)
        XCTAssertTrue(result.detailLine.contains("上次在3 天前"))
        XCTAssertTrue(result.detailLine.contains("近 30 天 2 次，此前 30 天 3 次"))
        XCTAssertTrue(result.detailLine.contains("间隔中位数约 14 天"))
        XCTAssertTrue(result.detailLine.contains("不等于完整备份"))
    }

    func testBackupFreshnessStaleAndFutureExcluded() {
        // 10/1、10/11 两次 + 1 条未来：上次 68 天前，间隔 10 天，
        // 只有 2 次不给间隔中位数，超 30 天提示。
        let dates = [date(10, 1), date(10, 11), date(12, 25)]
        let result = SettingsDeepeningPhase4.backupFreshnessTrend(
            exportDates: dates, now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.totalCount, 2)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.daysSinceLastExport, 68)
        XCTAssertNil(result.medianIntervalDays)
        XCTAssertEqual(result.longestGapDays, 10)
        XCTAssertTrue(result.needsAttention)
        XCTAssertTrue(result.detailLine.contains("两次导出间隔 10 天"))
        XCTAssertTrue(result.detailLine.contains("已超过 30 天没导出"))
    }

    func testBackupFreshnessEmptyAndSingle() {
        let empty = SettingsDeepeningPhase4.backupFreshnessTrend(
            exportDates: [], now: date(12, 18), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.daysSinceLastExport)
        XCTAssertTrue(empty.needsAttention)
        XCTAssertTrue(empty.detailLine.contains("还没有 PDF 报告导出记录"))

        let single = SettingsDeepeningPhase4.backupFreshnessTrend(
            exportDates: [date(12, 18)], now: date(12, 18),
            calendar: calendar)
        XCTAssertEqual(single.totalCount, 1)
        XCTAssertEqual(single.daysSinceLastExport, 0)
        XCTAssertNil(single.medianIntervalDays)
        XCTAssertNil(single.longestGapDays)
        XCTAssertFalse(single.needsAttention)
        XCTAssertTrue(single.detailLine.contains("上次在今天"))
        XCTAssertTrue(single.detailLine.contains("只有 1 次记录，看不出固定节奏"))
    }

    // MARK: 授权覆盖趋势

    func testAuthorizationCoverageBuckets() {
        // 8 项：年龄 0/1 天（1 天内 2 项）、4 天（2–7 天 1 项）、
        // 20 天（8–30 天 1 项）、61 天（超 30 天 1 项）、
        // 暂无 2 项、读取失败 1 项；年龄中位数 4 天。
        // 上次刷新 12/1，距今 17 天，提示。
        let catalog = (1...8).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(12, 18), "m2": date(12, 17),
                "m3": date(12, 14), "m4": date(11, 28),
                "m5": date(10, 18), "m8": date(12, 18)
            ],
            failedIDs: ["m8"],
            now: date(12, 18))
        let result = SettingsDeepeningPhase4.authorizationCoverageTrend(
            coverage: coverage, lastRefreshedAt: date(12, 1),
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.totalCount, 8)
        XCTAssertEqual(result.within1DayCount, 2)
        XCTAssertEqual(result.within7DaysCount, 1)
        XCTAssertEqual(result.within30DaysCount, 1)
        XCTAssertEqual(result.staleOver30DaysCount, 1)
        XCTAssertEqual(result.noRecordCount, 2)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertEqual(result.medianRecordAgeDays ?? 0, 4, accuracy: 0.001)
        XCTAssertEqual(result.daysSinceRefresh, 17)
        XCTAssertTrue(result.needsAttention)
        XCTAssertTrue(result.detailLine.contains("2 项最近记录在 1 天内"))
        XCTAssertTrue(result.detailLine.contains("1 项超过 30 天前"))
        XCTAssertTrue(result.detailLine.contains("已 17 天没有成功刷新"))
        XCTAssertTrue(result.detailLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.detailLine.contains("没有记录不等于测量正常"))
    }

    func testAuthorizationCoverageFreshNoAttention() {
        // 3 项年龄 0/1/3 天，中位数 1 天；昨天刷新，无失败不提示。
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(12, 18), "m2": date(12, 17),
                "m3": date(12, 15)
            ],
            failedIDs: [],
            now: date(12, 18))
        let result = SettingsDeepeningPhase4.authorizationCoverageTrend(
            coverage: coverage, lastRefreshedAt: date(12, 17),
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.within1DayCount, 2)
        XCTAssertEqual(result.within7DaysCount, 1)
        XCTAssertEqual(result.medianRecordAgeDays ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(result.daysSinceRefresh, 1)
        XCTAssertFalse(result.needsAttention)
    }

    func testAuthorizationCoverageEmptyAndNeverRefreshed() {
        let coverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(12, 18))
        let result = SettingsDeepeningPhase4.authorizationCoverageTrend(
            coverage: coverage, lastRefreshedAt: nil,
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.totalCount, 0)
        XCTAssertNil(result.medianRecordAgeDays)
        XCTAssertNil(result.daysSinceRefresh)
        XCTAssertTrue(result.needsAttention)
        XCTAssertTrue(result.detailLine.contains("指标目录为空"))
        XCTAssertTrue(result.detailLine.contains("还没有成功刷新过"))
    }
}
