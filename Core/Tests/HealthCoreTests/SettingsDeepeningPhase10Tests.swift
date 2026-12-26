import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase10Tests: XCTestCase {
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

    // MARK: 导出年度（now = 2026-12-18 周五 12 时，
    // 上一个完整自然年为 2025 年，本年为 2026 年）

    func testExportAnnualCalendarCounts() {
        // 逐年次数/天数 [4,7]；2025 年年内四季各 1 天、
        // 2026 年年内四季 [2,1,1,3]；2024/12/31 窗口外
        // 1 次、12/25 未来 1 条。
        let dates = [
            date(2025, 1, 10), date(2025, 4, 5),
            date(2025, 7, 5), date(2025, 10, 5),
            date(2026, 1, 10), date(2026, 2, 20),
            date(2026, 5, 10), date(2026, 8, 20),
            date(2026, 11, 10), date(2026, 12, 15),
            date(2026, 12, 18),
            date(2024, 12, 31), date(2026, 12, 25)
        ]
        let result = SettingsDeepeningPhase10.exportAnnualCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.years.count, 2)
        XCTAssertEqual(result.years.map(\.exportCount), [4, 7])
        XCTAssertEqual(result.years.map(\.exportDays), [4, 7])
        XCTAssertEqual(result.years.first?.label, "2025年")
        XCTAssertEqual(result.years.last?.label, "本年至今（2026年）")
        XCTAssertEqual(result.years.last?.isCurrentYear, true)
        XCTAssertEqual(result.years[0].quarterExportDays, [1, 1, 1, 1])
        XCTAssertEqual(result.years[1].quarterExportDays, [2, 1, 1, 3])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.years[1].lineText.contains(
            "导出 7 次、记了 7 天（第1季度 2 天、第2季度 1 天、第3季度 1 天、第4季度 3 天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "上一年 4 次、记了 4 天；本年至今 7 次、记了 7 天"))
        XCTAssertTrue(result.summaryLine.contains("不能与整年直接比"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 次更早的导出不在这两年内"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 条记录时间在未来"))
    }

    func testExportAnnualCalendarBoundariesAndEmpty() {
        // 年边界：2024/12/31 窗口外、2025/1/1 上一年
        // 第 1 季度、2025/12/31 上一年第 4 季度（同日
        // 两次只算一天）、2026/1/1 本年第 1 季度。
        let dates = [
            date(2024, 12, 31), date(2025, 1, 1),
            date(2025, 12, 31, 9), date(2025, 12, 31, 20),
            date(2026, 1, 1)
        ]
        let result = SettingsDeepeningPhase10.exportAnnualCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.years.map(\.exportCount), [3, 1])
        XCTAssertEqual(result.years.map(\.exportDays), [2, 1])
        XCTAssertEqual(result.years[0].quarterExportDays, [1, 0, 0, 1])
        XCTAssertEqual(result.years[1].quarterExportDays, [1, 0, 0, 0])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 0)

        let empty = SettingsDeepeningPhase10.exportAnnualCalendar(
            exportDates: [], now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.years.count, 2)
        XCTAssertEqual(empty.years.map(\.exportCount), [0, 0])
        XCTAssertTrue(empty.years[0].lineText.contains("没有导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "还没有可用的导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "没有记录不等于没导出过"))
    }

    // MARK: 覆盖年度（最近记录落年）

    func testCoverageAnnualCalendarCounts() {
        // 10 项：本年 3 项（12/18、5/15、1/1，年内四季
        // [1,1,0,1]）、上一年 4 项（12/31、8/20、5/15、
        // 2/10，年内四季各 1 项）、早于窗口 1 项
        // （2024/12/31）、暂无 1 项、读取失败 1 项；
        // 有记录 8 项，本年占 3/8 = 37.5%，渲染 38%。
        let catalog = (1...10).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 18), "m2": date(2026, 1, 1),
                "m3": date(2025, 12, 31), "m4": date(2025, 8, 20),
                "m5": date(2025, 2, 10), "m6": date(2024, 12, 31),
                "m7": date(2026, 5, 15), "m8": date(2025, 5, 15),
                "m10": date(2026, 12, 18)
            ],
            failedIDs: ["m10"],
            now: date(2026, 12, 18))
        let result = SettingsDeepeningPhase10.coverageAnnualCalendar(
            coverage: coverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.years.count, 2)
        XCTAssertEqual(result.years.map(\.metricCount), [4, 3])
        XCTAssertEqual(result.years.first?.label, "2025年")
        XCTAssertEqual(result.years.last?.label, "本年至今（2026年）")
        XCTAssertEqual(result.years.last?.isCurrentYear, true)
        XCTAssertEqual(result.years[0].quarterMetricCounts, [1, 1, 1, 1])
        XCTAssertEqual(result.years[1].quarterMetricCounts, [1, 1, 0, 1])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.recordedCount, 8)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertEqual(result.years.last?.shareOfRecorded ?? 0,
                       3.0 / 8.0, accuracy: 0.001)
        XCTAssertTrue(result.years.last?.lineText.contains(
            "3 项指标的最近记录停在这一年，占有记录指标的 38%（第1季度 1 项、第2季度 1 项、第3季度 0 项、第4季度 1 项）") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "3 项的最近记录停在本年"))
        XCTAssertTrue(result.summaryLine.contains("4 项停在上一年"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 项的最近记录早于这两年窗口"))
        XCTAssertTrue(result.summaryLine.contains("不能倒推过去各年"))
        XCTAssertTrue(result.summaryLine.contains("不能与整年直接比"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于测量正常"))
    }

    func testCoverageAnnualCalendarEmptyAndNone() {
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18))
        let empty = SettingsDeepeningPhase10.coverageAnnualCalendar(
            coverage: emptyCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.years.count, 2)
        XCTAssertEqual(empty.years.map(\.metricCount), [0, 0])
        XCTAssertEqual(empty.recordedCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))
        XCTAssertTrue(empty.years[0].lineText.contains(
            "没有指标的最近记录停在这一年"))

        // 全暂无/失败：不进落年，不给占比。
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18))
        let none = SettingsDeepeningPhase10.coverageAnnualCalendar(
            coverage: noneCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(none.recordedCount, 0)
        XCTAssertEqual(none.years.map(\.metricCount), [0, 0])
        XCTAssertNil(none.years.last?.shareOfRecorded)
        XCTAssertEqual(none.noRecordCount, 2)
        XCTAssertEqual(none.readFailedCount, 1)
        XCTAssertTrue(none.summaryLine.contains(
            "都没有可用的最近记录"))
    }
}
