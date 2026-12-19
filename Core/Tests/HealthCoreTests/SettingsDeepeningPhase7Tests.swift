import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase7Tests: XCTestCase {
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

    // MARK: 导出周历（now = 2026-12-18 周五 12 时，本周自 12/14，
    // 8 个完整周自 10/19 起）

    func testExportWeeklyCalendarCounts() {
        // 逐周次数 [1,1,0,0,0,1,1,2,2]、导出天数
        // [1,1,0,0,0,1,1,2,2]；最近 4 完整周导出 4 天、
        // 此前 4 周 2 天，占比高约 7 个百分点；
        // 10/18 窗口外 1 次、12/25 未来 1 条。
        let dates = [
            date(2026, 10, 20), date(2026, 10, 28),
            date(2026, 11, 25), date(2026, 12, 2),
            date(2026, 12, 10), date(2026, 12, 11),
            date(2026, 12, 15), date(2026, 12, 18),
            date(2026, 10, 18), date(2026, 12, 25)
        ]
        let result = SettingsDeepeningPhase7.exportWeeklyCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.exportCount),
                       [1, 1, 0, 0, 0, 1, 1, 2, 2])
        XCTAssertEqual(result.weeks.map(\.exportDays),
                       [1, 1, 0, 0, 0, 1, 1, 2, 2])
        XCTAssertEqual(result.weeks.first?.label, "10月19日那周")
        XCTAssertEqual(result.weeks.last?.label, "本周（12月14日起）")
        XCTAssertEqual(result.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.weeks[2].lineText.contains("没有导出记录"))
        XCTAssertTrue(result.weeks.last?.lineText.contains(
            "导出 2 次、记了 2 天") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "导出天数占比高约 7 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不能与整周直接比"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 次更早的导出不在这 9 周内"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 条记录时间在未来"))
    }

    func testExportWeeklyCalendarBoundariesAndEmpty() {
        // 周边界：10/18 窗口外、10/19 首周、12/13 末完整周
        // （周日）、12/14 本周；同日两次只算一天。
        let dates = [
            date(2026, 10, 18), date(2026, 10, 19),
            date(2026, 12, 13, 9), date(2026, 12, 13, 20),
            date(2026, 12, 14)
        ]
        let result = SettingsDeepeningPhase7.exportWeeklyCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.exportCount),
                       [1, 0, 0, 0, 0, 0, 0, 2, 1])
        XCTAssertEqual(result.weeks.map(\.exportDays),
                       [1, 0, 0, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        // 此前 4 周导出天数只有 1 天，不足不比较。
        XCTAssertTrue(result.summaryLine.contains("先不比较"))

        let empty = SettingsDeepeningPhase7.exportWeeklyCalendar(
            exportDates: [], now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.weeks.count, 9)
        XCTAssertEqual(empty.weeks.map(\.exportCount),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains(
            "还没有可用的导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "没有记录不等于没导出过"))
    }

    // MARK: 覆盖周历（最近记录落周）

    func testCoverageWeeklyCalendarCounts() {
        // 9 项：本周 2 项（12/18、12/14）、12/7 那周 2 项
        // （12/13、12/8）、11/30 那周 1 项（12/2）、
        // 11/16 那周 1 项（11/18）、早于窗口 1 项（10/1）、
        // 暂无 1 项、读取失败 1 项；有记录 7 项，
        // 本周占 2/7 约 29%，最近 4 完整周共 4 项。
        let catalog = (1...9).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 18), "m2": date(2026, 12, 14),
                "m3": date(2026, 12, 13), "m4": date(2026, 12, 8),
                "m5": date(2026, 12, 2), "m6": date(2026, 11, 18),
                "m7": date(2026, 10, 1), "m9": date(2026, 12, 18)
            ],
            failedIDs: ["m9"],
            now: date(2026, 12, 18))
        let result = SettingsDeepeningPhase7.coverageWeeklyCalendar(
            coverage: coverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.metricCount),
                       [0, 0, 0, 0, 1, 0, 1, 2, 2])
        XCTAssertEqual(result.weeks.first?.label, "10月19日那周")
        XCTAssertEqual(result.weeks.last?.label, "本周（12月14日起）")
        XCTAssertEqual(result.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(result.totalCount, 9)
        XCTAssertEqual(result.recordedCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertEqual(result.weeks.last?.shareOfRecorded ?? 0,
                       2.0 / 7.0, accuracy: 0.001)
        XCTAssertTrue(result.weeks[0].lineText.contains(
            "没有指标的最近记录停在这一周"))
        XCTAssertTrue(result.weeks.last?.lineText.contains(
            "2 项指标的最近记录停在这一周，占有记录指标的 29%") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "2 项的最近记录停在本周"))
        XCTAssertTrue(result.summaryLine.contains(
            "4 项停在最近 4 个完整周"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 项的最近记录早于这 9 周窗口"))
        XCTAssertTrue(result.summaryLine.contains("不能倒推过去各周"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于测量正常"))
    }

    func testCoverageWeeklyCalendarEmptyAndNone() {
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18))
        let empty = SettingsDeepeningPhase7.coverageWeeklyCalendar(
            coverage: emptyCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.weeks.count, 9)
        XCTAssertEqual(empty.weeks.map(\.metricCount),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(empty.recordedCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))

        // 全暂无/失败：不进落周，不给占比。
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18))
        let none = SettingsDeepeningPhase7.coverageWeeklyCalendar(
            coverage: noneCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(none.recordedCount, 0)
        XCTAssertEqual(none.weeks.map(\.metricCount),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertNil(none.weeks.last?.shareOfRecorded)
        XCTAssertEqual(none.noRecordCount, 2)
        XCTAssertEqual(none.readFailedCount, 1)
        XCTAssertTrue(none.summaryLine.contains(
            "都没有可用的最近记录"))
    }
}
