import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase11Tests: XCTestCase {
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

    // MARK: 导出时段（now = 2026-12-18 周五 12 时，
    // 窗口为 9 月 19 日至 12 月 17 日共 90 个完整日）

    func testExportDaypartCalendarCounts() {
        // 逐时段 [3,2,3,2]、占全部 [30,20,30,20]，
        // 并列最集中取晨间；晨间同日两次只算一天、
        // 周末 1 次；夜间含零点导出；窗口外/今天/未来各 1。
        let dates = [
            date(2026, 9, 19, 8), date(2026, 10, 5, 9),
            date(2026, 10, 5, 10),
            date(2026, 11, 2, 13), date(2026, 12, 1, 14),
            date(2026, 11, 7, 19), date(2026, 12, 10, 20),
            date(2026, 12, 10, 21),
            date(2026, 12, 16, 2), date(2026, 12, 17, 0),
            date(2026, 9, 18, 8), date(2026, 12, 18, 8),
            date(2026, 12, 18, 20)
        ]
        let result = SettingsDeepeningPhase11.exportDaypartCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.segments.count, 4)
        XCTAssertEqual(result.segments.map(\.exportCount), [3, 2, 3, 2])
        XCTAssertEqual(result.segments.map(\.exportDays), [2, 2, 2, 2])
        XCTAssertEqual(result.segments.map(\.sharePercent),
                       [30, 20, 30, 20])
        XCTAssertEqual(result.segments[0].weekdayCount, 2)
        XCTAssertEqual(result.segments[0].weekendCount, 1)
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "晨间（6–12时）：导出 3 次（2 天） · 占全部 30%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近 90 个完整日共导出 10 次"))
        XCTAssertTrue(result.summaryLine.contains(
            "导出最集中在晨间（3 次，占 30%）"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 次在近 90 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains(
            "今天的 1 次还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 条记录时间在未来"))
    }

    func testExportDaypartBoundariesAndEmpty() {
        // 段边界：6 时晨、12 时午、18 时晚、0 时夜；
        // 9/19 窗口首日计入、9/18 窗口外、12/18 今天。
        let dates = [
            date(2026, 9, 19, 6), date(2026, 9, 20, 12),
            date(2026, 9, 21, 18), date(2026, 9, 22, 0),
            date(2026, 9, 18, 8), date(2026, 12, 18, 8)
        ]
        let result = SettingsDeepeningPhase11.exportDaypartCalendar(
            exportDates: dates, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.segments.map(\.exportCount), [1, 1, 1, 1])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)

        // 只有晨间：其余三段逐段点名。
        let morningOnly = SettingsDeepeningPhase11.exportDaypartCalendar(
            exportDates: [date(2026, 12, 17, 8)],
            now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(morningOnly.segments.map(\.exportCount),
                       [1, 0, 0, 0])
        XCTAssertTrue(morningOnly.summaryLine.contains(
            "午间、晚间、夜间暂无导出记录"))
        XCTAssertTrue(morningOnly.segments[3].lineText.contains(
            "夜间（0–6时）：没有导出记录"))

        let empty = SettingsDeepeningPhase11.exportDaypartCalendar(
            exportDates: [], now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains(
            "近 90 个完整日没有导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "没有记录不等于没导出过"))
    }

    // MARK: 覆盖时段（最近记录落时段）

    func testCoverageDaypartCalendarCounts() {
        // 15 项：窗口内 11 项逐时段 [4,2,3,2]、占
        // [36,18,27,18]；窗口外 1 项（9/18）、今天
        // 1 项、暂无 1 项、读取失败 1 项；有记录 13 项。
        let catalog = (1...15).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 9, 19, 6), "m2": date(2026, 10, 5, 8),
                "m3": date(2026, 11, 2, 11), "m4": date(2026, 12, 17, 9),
                "m5": date(2026, 11, 3, 12), "m6": date(2026, 12, 1, 17),
                "m7": date(2026, 12, 2, 18), "m8": date(2026, 12, 10, 20),
                "m9": date(2026, 12, 16, 23),
                "m10": date(2026, 12, 15, 0), "m11": date(2026, 12, 16, 5),
                "m12": date(2026, 9, 18, 8), "m13": date(2026, 12, 18, 8),
                "m15": date(2026, 12, 18, 8)
            ],
            failedIDs: ["m15"],
            now: date(2026, 12, 18))
        let result = SettingsDeepeningPhase11.coverageDaypartCalendar(
            coverage: coverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(result.segments.count, 4)
        XCTAssertEqual(result.segments.map(\.metricCount), [4, 2, 3, 2])
        XCTAssertEqual(result.segments.map(\.sharePercent),
                       [36, 18, 27, 18])
        XCTAssertEqual(result.totalCount, 15)
        XCTAssertEqual(result.recordedCount, 13)
        XCTAssertEqual(result.inWindowCount, 11)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "晨间（6–12时）：4 项指标的最近记录停在这一时段"
                + " · 占窗口内落时段指标的 36%"))
        XCTAssertTrue(result.summaryLine.contains(
            "11 项的最近记录在近 90 个完整日窗口内"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近记录最集中在晨间（4 项，占 36%）"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 项的最近记录早于窗口"))
        XCTAssertTrue(result.summaryLine.contains(
            "不能倒推各时段平时的覆盖情况"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于测量正常"))
    }

    func testCoverageDaypartEmptyAndOutsideOnly() {
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18))
        let empty = SettingsDeepeningPhase11.coverageDaypartCalendar(
            coverage: emptyCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.metricCount), [0, 0, 0, 0])
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))
        XCTAssertTrue(empty.segments[0].lineText.contains(
            "没有指标的最近记录停在这一时段"))

        // 全暂无/失败：不进落时段，不给占比。
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18))
        let none = SettingsDeepeningPhase11.coverageDaypartCalendar(
            coverage: noneCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(none.recordedCount, 0)
        XCTAssertEqual(none.noRecordCount, 2)
        XCTAssertEqual(none.readFailedCount, 1)
        XCTAssertTrue(none.summaryLine.contains(
            "都没有可用的最近记录"))

        // 有记录但都在窗口外/今天：明说看不了分布，
        // 不报 0%。
        let outsideCoverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 9, 18, 8),
                "m2": date(2026, 12, 18, 8)
            ],
            failedIDs: [],
            now: date(2026, 12, 18))
        let outside = SettingsDeepeningPhase11.coverageDaypartCalendar(
            coverage: outsideCoverage, now: date(2026, 12, 18),
            calendar: calendar)
        XCTAssertEqual(outside.inWindowCount, 0)
        XCTAssertEqual(outside.outsideWindowCount, 1)
        XCTAssertEqual(outside.todayExcluded, 1)
        XCTAssertNil(outside.segments[0].sharePercent)
        XCTAssertTrue(outside.summaryLine.contains(
            "最近记录都不在近 90 个完整日窗口内"))
        XCTAssertTrue(outside.summaryLine.contains(
            "不说明各时段没数据"))
    }
}
