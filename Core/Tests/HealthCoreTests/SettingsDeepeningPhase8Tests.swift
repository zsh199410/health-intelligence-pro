import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase8Tests: XCTestCase {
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

    // MARK: 导出月历（now = 2026-12-18 周五 12 时，
    // 6 个完整月为 6–11 月，本月为 12 月）

    func testExportMonthlyCalendarCounts() {
        // 逐月次数/天数 [1,1,1,3,3,3,2]；此前 3 个月
        // 3 天/92 天约 3.3%，最近 3 个完整月 9 天/91 天
        // 约 9.9%，占比高约 7 个百分点；5/31 窗口外
        // 1 次、12/25 未来 1 条；11 月上半月 2 天、
        // 下半月 1 天。
        let dates = [
            date(2026, 6, 10), date(2026, 7, 20),
            date(2026, 8, 5),
            date(2026, 9, 5), date(2026, 9, 10),
            date(2026, 9, 20),
            date(2026, 10, 5), date(2026, 10, 10),
            date(2026, 10, 20),
            date(2026, 11, 5), date(2026, 11, 10),
            date(2026, 11, 20),
            date(2026, 12, 15), date(2026, 12, 18),
            date(2026, 5, 31), date(2026, 12, 25)
        ]
        let result = SettingsDeepeningPhase8.exportMonthlyCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.months.count, 7)
        XCTAssertEqual(result.months.map(\.exportCount),
                       [1, 1, 1, 3, 3, 3, 2])
        XCTAssertEqual(result.months.map(\.exportDays),
                       [1, 1, 1, 3, 3, 3, 2])
        XCTAssertEqual(result.months.first?.label, "2026年6月")
        XCTAssertEqual(result.months.last?.label,
                       "本月至今（2026年12月）")
        XCTAssertEqual(result.months.last?.isCurrentMonth, true)
        XCTAssertEqual(result.months[5].firstHalfDays, 2)
        XCTAssertEqual(result.months[5].secondHalfDays, 1)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months[5].lineText.contains(
            "导出 3 次、记了 3 天（上半月 2 天、下半月 1 天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "导出天数占比高约 7 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不能与整月直接比"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 次更早的导出不在这 7 个月内"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 条记录时间在未来"))
    }

    func testExportMonthlyCalendarBoundariesAndEmpty() {
        // 月边界：5/31 窗口外、6/1 首月、11/30 末完整月
        // 下半月、12/1 本月；同日两次只算一天。
        let dates = [
            date(2026, 5, 31), date(2026, 6, 1),
            date(2026, 11, 30, 9), date(2026, 11, 30, 20),
            date(2026, 12, 1)
        ]
        let result = SettingsDeepeningPhase8.exportMonthlyCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.months.map(\.exportCount),
                       [1, 0, 0, 0, 0, 2, 1])
        XCTAssertEqual(result.months.map(\.exportDays),
                       [1, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(result.months[5].secondHalfDays, 1)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.months[1].lineText.contains("没有导出记录"))
        // 此前 3 个月导出天数只有 1 天，不足不比较。
        XCTAssertTrue(result.summaryLine.contains("先不比较"))

        let empty = SettingsDeepeningPhase8.exportMonthlyCalendar(
            exportDates: [], now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.months.count, 7)
        XCTAssertEqual(empty.months.map(\.exportCount),
                       [0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains(
            "还没有可用的导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "没有记录不等于没导出过"))
    }

    // MARK: 覆盖月历（最近记录落月）

    func testCoverageMonthlyCalendarCounts() {
        // 9 项：本月 2 项（12/18、12/1）、11 月 2 项
        // （11/30、11/10）、10 月 1 项（10/15）、
        // 8 月 1 项（8/20）、早于窗口 1 项（5/1）、
        // 暂无 1 项、读取失败 1 项；有记录 7 项，
        // 本月占 2/7 约 29%，最近 3 个完整月共 3 项。
        let catalog = (1...9).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 18), "m2": date(2026, 12, 1),
                "m3": date(2026, 11, 30), "m4": date(2026, 11, 10),
                "m5": date(2026, 10, 15), "m6": date(2026, 8, 20),
                "m7": date(2026, 5, 1), "m9": date(2026, 12, 18)
            ],
            failedIDs: ["m9"],
            now: date(2026, 12, 18))
        let result = SettingsDeepeningPhase8.coverageMonthlyCalendar(
            coverage: coverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.months.count, 7)
        XCTAssertEqual(result.months.map(\.metricCount),
                       [0, 0, 1, 0, 1, 2, 2])
        XCTAssertEqual(result.months.first?.label, "2026年6月")
        XCTAssertEqual(result.months.last?.label,
                       "本月至今（2026年12月）")
        XCTAssertEqual(result.months.last?.isCurrentMonth, true)
        XCTAssertEqual(result.totalCount, 9)
        XCTAssertEqual(result.recordedCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertEqual(result.months.last?.shareOfRecorded ?? 0,
                       2.0 / 7.0, accuracy: 0.001)
        XCTAssertTrue(result.months[0].lineText.contains(
            "没有指标的最近记录停在这一月"))
        XCTAssertTrue(result.months.last?.lineText.contains(
            "2 项指标的最近记录停在这一月，占有记录指标的 29%") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "2 项的最近记录停在本月"))
        XCTAssertTrue(result.summaryLine.contains(
            "3 项停在最近 3 个完整月"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 项的最近记录早于这 7 个月窗口"))
        XCTAssertTrue(result.summaryLine.contains("不能倒推过去各月"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于测量正常"))
    }

    func testCoverageMonthlyCalendarEmptyAndNone() {
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18))
        let empty = SettingsDeepeningPhase8.coverageMonthlyCalendar(
            coverage: emptyCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.months.count, 7)
        XCTAssertEqual(empty.months.map(\.metricCount),
                       [0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(empty.recordedCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))

        // 全暂无/失败：不进落月，不给占比。
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18))
        let none = SettingsDeepeningPhase8.coverageMonthlyCalendar(
            coverage: noneCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(none.recordedCount, 0)
        XCTAssertEqual(none.months.map(\.metricCount),
                       [0, 0, 0, 0, 0, 0, 0])
        XCTAssertNil(none.months.last?.shareOfRecorded)
        XCTAssertEqual(none.noRecordCount, 2)
        XCTAssertEqual(none.readFailedCount, 1)
        XCTAssertTrue(none.summaryLine.contains(
            "都没有可用的最近记录"))
    }
}
