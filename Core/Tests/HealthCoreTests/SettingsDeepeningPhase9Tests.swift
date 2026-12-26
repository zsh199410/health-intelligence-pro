import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase9Tests: XCTestCase {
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

    // MARK: 导出季度（now = 2026-12-18 周五 12 时，
    // 3 个完整季度为 2026 年第 1–3 季度，本季度为第 4 季度）

    func testExportQuarterlyCalendarCounts() {
        // 逐季次数/天数 [3,3,9,4]；第 3 季度季内三月
        // 各 3 天、本季度季内三月 [1,1,2]；最近完整季
        // 9 天/92 天约 9.8%，上一完整季 3 天/91 天约
        // 3.3%，占比高约 6 个百分点；2025/12/31 窗口外
        // 1 次、12/25 未来 1 条。
        let dates = [
            date(2026, 1, 10), date(2026, 2, 20),
            date(2026, 3, 5),
            date(2026, 4, 5), date(2026, 5, 10),
            date(2026, 6, 20),
            date(2026, 7, 5), date(2026, 7, 10),
            date(2026, 7, 20),
            date(2026, 8, 5), date(2026, 8, 10),
            date(2026, 8, 20),
            date(2026, 9, 5), date(2026, 9, 10),
            date(2026, 9, 20),
            date(2026, 10, 5), date(2026, 11, 10),
            date(2026, 12, 15), date(2026, 12, 18),
            date(2025, 12, 31), date(2026, 12, 25)
        ]
        let result = SettingsDeepeningPhase9.exportQuarterlyCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.quarters.count, 4)
        XCTAssertEqual(result.quarters.map(\.exportCount),
                       [3, 3, 9, 4])
        XCTAssertEqual(result.quarters.map(\.exportDays),
                       [3, 3, 9, 4])
        XCTAssertEqual(result.quarters.first?.label, "2026年第1季度")
        XCTAssertEqual(result.quarters.last?.label,
                       "本季度至今（2026年第4季度）")
        XCTAssertEqual(result.quarters.last?.isCurrentQuarter, true)
        XCTAssertEqual(result.quarters[2].monthExportDays, [3, 3, 3])
        XCTAssertEqual(result.quarters[3].monthExportDays, [1, 1, 2])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.quarters[2].lineText.contains(
            "导出 9 次、记了 9 天（首月 3 天、次月 3 天、末月 3 天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "导出天数占比高约 6 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不能与整季直接比"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 次更早的导出不在这 4 个季度内"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 条记录时间在未来"))
    }

    func testExportQuarterlyCalendarBoundariesAndEmpty() {
        // 季边界：2025/12/31 窗口外、2026/1/1 首季首月、
        // 9/30 末完整季末月、10/1 本季首月；同日两次
        // 只算一天。
        let dates = [
            date(2025, 12, 31), date(2026, 1, 1),
            date(2026, 9, 30, 9), date(2026, 9, 30, 20),
            date(2026, 10, 1)
        ]
        let result = SettingsDeepeningPhase9.exportQuarterlyCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.exportCount),
                       [1, 0, 2, 1])
        XCTAssertEqual(result.quarters.map(\.exportDays),
                       [1, 0, 1, 1])
        XCTAssertEqual(result.quarters[0].monthExportDays, [1, 0, 0])
        XCTAssertEqual(result.quarters[2].monthExportDays, [0, 0, 1])
        XCTAssertEqual(result.quarters[3].monthExportDays, [1, 0, 0])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.quarters[1].lineText.contains("没有导出记录"))
        // 上一完整季导出天数为 0，不足不比较。
        XCTAssertTrue(result.summaryLine.contains("先不比较"))

        let empty = SettingsDeepeningPhase9.exportQuarterlyCalendar(
            exportDates: [], now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.quarters.count, 4)
        XCTAssertEqual(empty.quarters.map(\.exportCount),
                       [0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains(
            "还没有可用的导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "没有记录不等于没导出过"))
    }

    // MARK: 覆盖季度（最近记录落季）

    func testCoverageQuarterlyCalendarCounts() {
        // 10 项：本季度 2 项（12/18、10/1，季内三月
        // [1,0,1]）、第 3 季度 3 项（9/30、8/20、7/1，
        // 季内三月各 1 项）、第 2 季度 1 项（5/15）、
        // 第 1 季度 1 项（2/10）、早于窗口 1 项
        // （2025/12/31）、暂无 1 项、读取失败 1 项；
        // 有记录 8 项，本季度占 2/8 = 25%。
        let catalog = (1...10).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 18), "m2": date(2026, 10, 1),
                "m3": date(2026, 9, 30), "m4": date(2026, 8, 20),
                "m5": date(2026, 7, 1), "m6": date(2026, 5, 15),
                "m7": date(2026, 2, 10), "m8": date(2025, 12, 31),
                "m10": date(2026, 12, 18)
            ],
            failedIDs: ["m10"],
            now: date(2026, 12, 18))
        let result = SettingsDeepeningPhase9.coverageQuarterlyCalendar(
            coverage: coverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.quarters.count, 4)
        XCTAssertEqual(result.quarters.map(\.metricCount),
                       [1, 1, 3, 2])
        XCTAssertEqual(result.quarters.first?.label, "2026年第1季度")
        XCTAssertEqual(result.quarters.last?.label,
                       "本季度至今（2026年第4季度）")
        XCTAssertEqual(result.quarters.last?.isCurrentQuarter, true)
        XCTAssertEqual(result.quarters[2].monthMetricCounts, [1, 1, 1])
        XCTAssertEqual(result.quarters[3].monthMetricCounts, [1, 0, 1])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.recordedCount, 8)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertEqual(result.quarters.last?.shareOfRecorded ?? 0,
                       2.0 / 8.0, accuracy: 0.001)
        XCTAssertTrue(result.quarters.last?.lineText.contains(
            "2 项指标的最近记录停在这一季，占有记录指标的 25%（首月 1 项、次月 0 项、末月 1 项）") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "2 项的最近记录停在本季度"))
        XCTAssertTrue(result.summaryLine.contains(
            "3 项停在最近一个完整季度"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 项的最近记录早于这 4 个季度窗口"))
        XCTAssertTrue(result.summaryLine.contains("不能倒推过去各季"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于测量正常"))
    }

    func testCoverageQuarterlyCalendarEmptyAndNone() {
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18))
        let empty = SettingsDeepeningPhase9.coverageQuarterlyCalendar(
            coverage: emptyCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.quarters.count, 4)
        XCTAssertEqual(empty.quarters.map(\.metricCount),
                       [0, 0, 0, 0])
        XCTAssertEqual(empty.recordedCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))
        XCTAssertTrue(empty.quarters[0].lineText.contains(
            "没有指标的最近记录停在这一季"))

        // 全暂无/失败：不进落季，不给占比。
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18))
        let none = SettingsDeepeningPhase9.coverageQuarterlyCalendar(
            coverage: noneCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(none.recordedCount, 0)
        XCTAssertEqual(none.quarters.map(\.metricCount),
                       [0, 0, 0, 0])
        XCTAssertNil(none.quarters.last?.shareOfRecorded)
        XCTAssertEqual(none.noRecordCount, 2)
        XCTAssertEqual(none.readFailedCount, 1)
        XCTAssertTrue(none.summaryLine.contains(
            "都没有可用的最近记录"))
    }
}
