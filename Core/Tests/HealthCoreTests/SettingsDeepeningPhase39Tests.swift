import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase39Tests: XCTestCase {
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

    // MARK: 导出近168天对照（now = 2026-12-18 周五 12 时，
    // 近168天为 2026 年 7 月 3 日至 12 月 17 日，
    // 此前168天为 2026 年 1 月 16 日至 7 月 2 日）

    func testExportRolling168Counts() {
        // 近168天 6 次 5 天（12/6 同日两次算一天）
        // 有导出占比 3%（5/168），此前168天 4 次 3 天占比 2%（3/168），
        // 相差高 1.2 个百分点（未四舍五入值）；
        // 窗口外/今天/未来各 1。
        let dates = [
            date(2026, 7, 3, 0, 0), date(2026, 12, 6, 8, 0),
            date(2026, 12, 6, 9, 0), date(2026, 12, 10, 12, 0),
            date(2026, 12, 14, 12, 0), date(2026, 12, 17, 23, 0),
            date(2026, 1, 16, 0, 0), date(2026, 6, 30, 8, 0),
            date(2026, 6, 30, 9, 0), date(2026, 7, 2, 23, 0),
            date(2026, 1, 15, 23, 0), date(2026, 12, 18, 8, 0),
            date(2026, 12, 18, 20, 0)
        ]
        let result = SettingsDeepeningPhase39
            .exportRolling168(
                exportDates: dates,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.exportCount), [6, 4])
        XCTAssertEqual(result.segments.map(\.exportDays), [5, 3])
        XCTAssertEqual(result.segments.map(\.sharePercent), [3, 2])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近168天：导出 6 次（5 天） · 有导出天数占该段 168 天的 3%"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前168天：导出 4 次（3 天） · 有导出天数占该段 168 天的 2%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近 336 个完整日共导出 10 次"))
        XCTAssertTrue(result.summaryLine.contains(
            "近168天有导出占比比此前168天高 1.2 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "滚动对照，不按自然周切分"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十一二十二周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于当时没导出过、也不等于数据丢失"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 次在近 336 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains(
            "今天的 1 次还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 条记录时间在未来"))
    }

    func testExportRolling168BoundariesAndEmpty() {
        // 段边界：1/15 23:59 窗口外、1/16 0 时此前段首日、
        // 7/2 23:59 此前段末日、7/3 0 时近段首日、
        // 12/17 23:59 近段末日、12/18 0 时今天；
        // 两段各 2 次 2 天占比 1%（2/168），相差相同 0.0 个百分点。
        let dates = [
            date(2026, 1, 15, 23, 59), date(2026, 1, 16, 0, 0),
            date(2026, 7, 2, 23, 59), date(2026, 7, 3, 0, 0),
            date(2026, 12, 17, 23, 59), date(2026, 12, 18, 0, 0)
        ]
        let result = SettingsDeepeningPhase39
            .exportRolling168(
                exportDates: dates,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(result.segments.map(\.exportCount), [2, 2])
        XCTAssertEqual(result.segments.map(\.exportDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.sharePercent), [1, 1])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.summaryLine.contains(
            "近168天有导出占比比此前168天相同 0.0 个百分点"))

        // 只有近168天：此前段点名不能对照，不报相差、占比 nil。
        let recentOnly = SettingsDeepeningPhase39
            .exportRolling168(
                exportDates: [date(2026, 12, 10, 12, 0)],
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.exportCount), [1, 0])
        XCTAssertNil(recentOnly.segments[1].sharePercent)
        XCTAssertTrue(recentOnly.segments[1].lineText.contains(
            "此前168天：没有导出记录"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前168天没有导出记录，两段不能对照，不报相差"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "没有记录不等于那段没导出过"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))

        let empty = SettingsDeepeningPhase39
            .exportRolling168(
                exportDates: [],
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertNil(empty.segments[1].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains(
            "近 336 个完整日没有导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "没有记录不等于当时没导出过、也不等于数据丢失"))
    }

    // MARK: 覆盖近168天对照（最近记录落段）

    func testCoverageRolling168Counts() {
        // 12 项：近168天 5 项、此前168天 3 项，窗口内 8 项，
        // 占 [63,38]%（62.5/37.5 按 Swift rounded() 远离零），
        // 相差高 25.0 个百分点；
        // 窗口外 1 项（1/15）、今天 1 项、
        // 暂无 1 项、读取失败 1 项（失败不进有记录）；
        // 有记录 10 项。
        let catalog = (1...12).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 7, 3, 0, 0),
                "m2": date(2026, 12, 7, 12, 0),
                "m3": date(2026, 12, 10, 12, 0),
                "m4": date(2026, 12, 14, 12, 0),
                "m5": date(2026, 12, 17, 23, 0),
                "m6": date(2026, 1, 16, 0, 0),
                "m7": date(2026, 6, 30, 12, 0),
                "m8": date(2026, 7, 2, 23, 0),
                "m9": date(2026, 1, 15, 12, 0),
                "m10": date(2026, 12, 18, 8, 0),
                "m12": date(2026, 12, 18, 8, 0)
            ],
            failedIDs: ["m12"],
            now: date(2026, 12, 18, 12, 0))
        let result = SettingsDeepeningPhase39
            .coverageRolling168(
                coverage: coverage,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.metricCount), [5, 3])
        XCTAssertEqual(result.segments.map(\.sharePercent), [63, 38])
        XCTAssertEqual(result.totalCount, 12)
        XCTAssertEqual(result.recordedCount, 10)
        XCTAssertEqual(result.inWindowCount, 8)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近168天：5 项指标的最近记录停在这一段"
                + " · 占近 336 个完整日内落段指标的 63%"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前168天：3 项指标的最近记录停在这一段"
                + " · 占近 336 个完整日内落段指标的 38%"))
        XCTAssertTrue(result.summaryLine.contains(
            "8 项的最近记录在近 336 个完整日窗口内"))
        XCTAssertTrue(result.summaryLine.contains(
            "近168天落段占比比此前168天高 25.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "滚动对照，不按自然周切分"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十一二十二周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 项的最近记录早于窗口"))
        XCTAssertTrue(result.summaryLine.contains(
            "不能倒推平时各段的覆盖情况"))
        XCTAssertTrue(result.summaryLine.contains(
            "不说明那段没数据、也不等于数据丢失"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于测量正常"))
        XCTAssertTrue(result.summaryLine.contains(
            "主睡眠只读近 186 天，336 天对照窗此前段"
                + "最前面 150 天的主睡眠可能读不到，"
                + "此前段覆盖可能低估"))
    }

    func testCoverageRolling168EmptyAndOutsideOnly() {
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18, 12, 0))
        let empty = SettingsDeepeningPhase39
            .coverageRolling168(
                coverage: emptyCoverage,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.metricCount), [0, 0])
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))
        XCTAssertTrue(empty.segments[0].lineText.contains(
            "近168天：没有指标的最近记录停在这一段"))

        // 全暂无/失败：不进落段，不给占比。
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18, 12, 0))
        let none = SettingsDeepeningPhase39
            .coverageRolling168(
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
                "m1": date(2026, 1, 15, 12, 0),
                "m2": date(2026, 12, 18, 8, 0)
            ],
            failedIDs: [],
            now: date(2026, 12, 18, 12, 0))
        let outside = SettingsDeepeningPhase39
            .coverageRolling168(
                coverage: outsideCoverage,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(outside.inWindowCount, 0)
        XCTAssertEqual(outside.outsideWindowCount, 1)
        XCTAssertEqual(outside.todayExcluded, 1)
        XCTAssertNil(outside.segments[0].sharePercent)
        XCTAssertTrue(outside.summaryLine.contains(
            "最近记录都不在近 336 个完整日窗口内"))
        XCTAssertTrue(outside.summaryLine.contains(
            "不说明哪段没数据、也不等于数据丢失"))
        XCTAssertTrue(outside.summaryLine.contains(
            "最前面 150 天的主睡眠可能读不到"))

        // 只有近168天落段：此前段点名不能对照，不报相差。
        let recentCoverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: ["m1": date(2026, 12, 10, 12, 0)],
            failedIDs: ["m3"],
            now: date(2026, 12, 18, 12, 0))
        let recentOnly = SettingsDeepeningPhase39
            .coverageRolling168(
                coverage: recentCoverage,
                now: date(2026, 12, 18, 12, 0),
                calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.metricCount), [1, 0])
        XCTAssertEqual(recentOnly.segments[0].sharePercent, 100)
        XCTAssertNil(recentOnly.segments[1].sharePercent)
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前168天没有指标的最近记录，两段不能对照，不报相差"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))
    }
}
