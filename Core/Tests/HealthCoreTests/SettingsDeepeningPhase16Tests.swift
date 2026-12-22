import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase16Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    // 辅助函数无默认参数，调用逐项显式传全（145 教训）。
    private func date(_ year: Int, _ month: Int, _ day: Int,
                      _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day,
            hour: hour, minute: minute))!
    }

    // MARK: 导出近7天对照（now = 2026-12-18 周五 12 时，
    // 近7天为 2026 年 12 月 11 日至 12 月 17 日，
    // 此前7天为 2026 年 12 月 4 日至 12 月 10 日）

    func testExportRolling7Counts() {
        // 近7天 5 次 4 天（12/13 同日两次算一天）
        // 有导出占比 57%，此前7天 3 次 3 天占比 43%，
        // 相差高 14.3 个百分点（未四舍五入值）；
        // 窗口外/今天/未来各 1。
        let dates = [
            date(2026, 12, 11, 0, 0), date(2026, 12, 13, 8, 0),
            date(2026, 12, 13, 9, 0), date(2026, 12, 15, 12, 0),
            date(2026, 12, 17, 23, 0),
            date(2026, 12, 4, 0, 0), date(2026, 12, 7, 12, 0),
            date(2026, 12, 10, 23, 0),
            date(2026, 12, 3, 23, 0), date(2026, 12, 18, 8, 0),
            date(2026, 12, 18, 20, 0)
        ]
        let result = SettingsDeepeningPhase16
            .exportRolling7(
                exportDates: dates,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.exportCount), [5, 3])
        XCTAssertEqual(result.segments.map(\.exportDays), [4, 3])
        XCTAssertEqual(result.segments.map(\.sharePercent), [57, 43])
        XCTAssertEqual(result.totalCount, 8)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近7天：导出 5 次（4 天） · 有导出天数占该段 7 天的 57%"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前7天：导出 3 次（3 天） · 有导出天数占该段 7 天的 43%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近 14 个完整日共导出 8 次"))
        XCTAssertTrue(result.summaryLine.contains(
            "近7天有导出占比比此前7天高 14.3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "滚动对照，不按自然周切分"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段只有 7 天，占比更易被单次记录左右，只看个大概"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于当时没导出过、也不等于数据丢失"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 次在近 14 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains(
            "今天的 1 次还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 条记录时间在未来"))
    }

    func testExportRolling7BoundariesAndEmpty() {
        // 段边界：12/3 23:59 窗口外、12/4 0 时此前段首日、
        // 12/10 23:59 此前段末日、12/11 0 时近段首日、
        // 12/17 23:59 近段末日、12/18 0 时今天；
        // 两段各 2 次 2 天占比 29%，相差相同 0.0 个百分点。
        let dates = [
            date(2026, 12, 3, 23, 59), date(2026, 12, 4, 0, 0),
            date(2026, 12, 10, 23, 59), date(2026, 12, 11, 0, 0),
            date(2026, 12, 17, 23, 59), date(2026, 12, 18, 0, 0)
        ]
        let result = SettingsDeepeningPhase16
            .exportRolling7(
                exportDates: dates,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(result.segments.map(\.exportCount), [2, 2])
        XCTAssertEqual(result.segments.map(\.exportDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.sharePercent), [29, 29])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.summaryLine.contains(
            "近7天有导出占比比此前7天相同 0.0 个百分点"))

        // 只有近7天：此前段点名不能对照，不报相差、占比 nil。
        let recentOnly = SettingsDeepeningPhase16
            .exportRolling7(
                exportDates: [date(2026, 12, 13, 12, 0)],
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.exportCount), [1, 0])
        XCTAssertNil(recentOnly.segments[1].sharePercent)
        XCTAssertTrue(recentOnly.segments[1].lineText.contains(
            "此前7天：没有导出记录"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前7天没有导出记录，两段不能对照，不报相差"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "没有记录不等于那段没导出过"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))

        let empty = SettingsDeepeningPhase16
            .exportRolling7(
                exportDates: [],
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertNil(empty.segments[1].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains(
            "近 14 个完整日没有导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "没有记录不等于当时没导出过、也不等于数据丢失"))
    }

    // MARK: 覆盖近7天对照（最近记录落段）

    func testCoverageRolling7Counts() {
        // 10 项：近7天 4 项、此前7天 2 项，窗口内 6 项，
        // 占 [67,33]%，相差高 33.3 个百分点；
        // 窗口外 1 项（12/3）、今天 1 项、
        // 暂无 1 项、读取失败 1 项（失败不进有记录）；
        // 有记录 8 项。
        let catalog = (1...10).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 11, 0, 0),
                "m2": date(2026, 12, 13, 12, 0),
                "m3": date(2026, 12, 15, 12, 0),
                "m4": date(2026, 12, 17, 23, 0),
                "m5": date(2026, 12, 4, 0, 0),
                "m6": date(2026, 12, 10, 23, 0),
                "m7": date(2026, 12, 3, 12, 0),
                "m8": date(2026, 12, 18, 8, 0),
                "m10": date(2026, 12, 18, 8, 0)
            ],
            failedIDs: ["m10"],
            now: date(2026, 12, 18, 12, 0))
        let result = SettingsDeepeningPhase16
            .coverageRolling7(
                coverage: coverage,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.metricCount), [4, 2])
        XCTAssertEqual(result.segments.map(\.sharePercent), [67, 33])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.recordedCount, 8)
        XCTAssertEqual(result.inWindowCount, 6)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近7天：4 项指标的最近记录停在这一段"
                + " · 占近 14 个完整日内落段指标的 67%"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前7天：2 项指标的最近记录停在这一段"
                + " · 占近 14 个完整日内落段指标的 33%"))
        XCTAssertTrue(result.summaryLine.contains(
            "6 项的最近记录在近 14 个完整日窗口内"))
        XCTAssertTrue(result.summaryLine.contains(
            "近7天落段占比比此前7天高 33.3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "滚动对照，不按自然周切分"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段只有 7 天，占比更易被单次记录左右，只看个大概"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 项的最近记录早于窗口"))
        XCTAssertTrue(result.summaryLine.contains(
            "不能倒推平时各段的覆盖情况"))
        XCTAssertTrue(result.summaryLine.contains(
            "不说明那段没数据、也不等于数据丢失"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于测量正常"))
    }

    func testCoverageRolling7EmptyAndOutsideOnly() {
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18, 12, 0))
        let empty = SettingsDeepeningPhase16
            .coverageRolling7(
                coverage: emptyCoverage,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.metricCount), [0, 0])
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))
        XCTAssertTrue(empty.segments[0].lineText.contains(
            "近7天：没有指标的最近记录停在这一段"))

        // 全暂无/失败：不进落段，不给占比。
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18, 12, 0))
        let none = SettingsDeepeningPhase16
            .coverageRolling7(
                coverage: noneCoverage,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(none.recordedCount, 0)
        XCTAssertEqual(none.noRecordCount, 2)
        XCTAssertEqual(none.readFailedCount, 1)
        XCTAssertTrue(none.summaryLine.contains(
            "都没有可用的最近记录"))
        XCTAssertTrue(none.summaryLine.contains(
            "也不等于数据丢失"))

        // 有记录但都在窗口外/今天：明说看不了分布，不报 0%。
        let outsideCoverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 3, 12, 0),
                "m2": date(2026, 12, 18, 8, 0)
            ],
            failedIDs: [],
            now: date(2026, 12, 18, 12, 0))
        let outside = SettingsDeepeningPhase16
            .coverageRolling7(
                coverage: outsideCoverage,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(outside.inWindowCount, 0)
        XCTAssertEqual(outside.outsideWindowCount, 1)
        XCTAssertEqual(outside.todayExcluded, 1)
        XCTAssertNil(outside.segments[0].sharePercent)
        XCTAssertTrue(outside.summaryLine.contains(
            "最近记录都不在近 14 个完整日窗口内"))
        XCTAssertTrue(outside.summaryLine.contains(
            "不说明哪段没数据、也不等于数据丢失"))

        // 只有近7天落段：此前段点名不能对照，不报相差。
        let recentCoverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: ["m1": date(2026, 12, 13, 12, 0)],
            failedIDs: ["m3"],
            now: date(2026, 12, 18, 12, 0))
        let recentOnly = SettingsDeepeningPhase16
            .coverageRolling7(
                coverage: recentCoverage,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.metricCount), [1, 0])
        XCTAssertEqual(recentOnly.segments[0].sharePercent, 100)
        XCTAssertNil(recentOnly.segments[1].sharePercent)
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前7天没有指标的最近记录，两段不能对照，不报相差"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))
    }
}
