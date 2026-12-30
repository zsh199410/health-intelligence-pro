import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase14Tests: XCTestCase {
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

    // MARK: 导出月份（now = 2026-12-18 周五 12 时，
    // 窗口为 2025 年 12 月 18 日至 2026 年 12 月 17 日
    // 共 365 个完整日，一月至十二月各
    // 31、28、31、30、31、30、31、31、30、31、30、31 天，
    // 十二月由去年 14 天与今年 17 天合并）

    func testExportMonthCounts() {
        // 逐月次数 [2,1,1,1,1,1,1,1,1,1,1,2]、导出天数
        // [1,1,1,1,1,1,1,1,1,1,1,2]（一月同日两次算一天，
        // 十二月跨年合并两天）、占全部 [14,7,…,7,14]%；
        // 最高一月与十二月、最低二月至十一月，
        // 相差 7.1 个百分点（未四舍五入值）；
        // 窗口外/今天/未来各 1。
        let dates = [
            date(2026, 1, 10, 8), date(2026, 1, 10, 9),
            date(2026, 2, 15), date(2026, 3, 15),
            date(2026, 4, 15), date(2026, 5, 15),
            date(2026, 6, 15), date(2026, 7, 15),
            date(2026, 8, 15), date(2026, 9, 15),
            date(2026, 10, 15), date(2026, 11, 15),
            date(2025, 12, 20), date(2026, 12, 10),
            date(2025, 12, 17), date(2026, 12, 18, 8),
            date(2026, 12, 18, 20)
        ]
        let result = SettingsDeepeningPhase14
            .exportMonthCalendar(
                exportDates: dates, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(result.segments.count, 12)
        XCTAssertEqual(result.segments.map(\.exportCount),
                       [2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.segments.map(\.exportDays),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.segments.map(\.windowDays),
                       [31, 28, 31, 30, 31, 30,
                        31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.segments.map(\.sharePercent),
                       [14, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 14])
        XCTAssertEqual(result.totalCount, 14)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "一月（窗口内 31 天）：导出 2 次（1 天） · 占全部 14%"))
        XCTAssertTrue(result.segments[11].lineText.contains(
            "十二月（窗口内 31 天）：导出 2 次（2 天） · 占全部 14%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近 365 个完整日共导出 14 次"))
        XCTAssertTrue(result.summaryLine.contains(
            "一月至十二月都有导出记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "占全部比例最高的是" + "一月、十二月"))
        XCTAssertTrue(result.summaryLine.contains(
            "最低的是" + "二月、三月、四月、五月、六月、"
                + "七月、八月、九月、十月、十一月"))
        XCTAssertTrue(result.summaryLine.contains(
            "相差 7.1 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "次数与占全部比例不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains(
            "不同年份的同一个月合并计算"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于当时没导出过、也不等于数据丢失"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 次在近 365 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains(
            "今天的 1 次还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 条记录时间在未来"))
    }

    func testExportMonthBoundariesAndEmpty() {
        // 月份与窗口边界：2025/12/18 0 时窗口首日归十二月、
        // 2025/12/17 窗口外、2026/1/1 0 时归一月、
        // 2026/2/28 23 时归二月、2026/3/1 0 时归三月、
        // 2026/12/17 23 时窗口末日归十二月（跨年合并）、
        // 2026/12/18 今天。
        let dates = [
            date(2025, 12, 18, 0), date(2025, 12, 17),
            date(2026, 1, 1, 0), date(2026, 2, 28, 23),
            date(2026, 3, 1, 0), date(2026, 12, 17, 23),
            date(2026, 12, 18, 8)
        ]
        let result = SettingsDeepeningPhase14
            .exportMonthCalendar(
                exportDates: dates, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(result.segments.map(\.exportCount),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(result.segments.map(\.windowDays),
                       [31, 28, 31, 30, 31, 30,
                        31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.summaryLine.contains(
            "四月、五月、六月、七月、八月、九月、"
                + "十月、十一月暂无导出记录"))

        // 只有一月：其余十一个月逐月点名，不报相差。
        let januaryOnly = SettingsDeepeningPhase14
            .exportMonthCalendar(
                exportDates: [date(2026, 1, 15)],
                now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(januaryOnly.segments.map(\.exportCount),
                       [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(januaryOnly.summaryLine.contains(
            "二月、三月、四月、五月、六月、七月、八月、"
                + "九月、十月、十一月、十二月暂无导出记录"))
        XCTAssertTrue(januaryOnly.summaryLine.contains(
            "只有一个月份有导出记录，不比较月份占比"))
        XCTAssertFalse(januaryOnly.summaryLine.contains("个百分点"))
        XCTAssertTrue(januaryOnly.segments[11].lineText.contains(
            "十二月（窗口内 31 天）：没有导出记录"))

        let empty = SettingsDeepeningPhase14
            .exportMonthCalendar(
                exportDates: [], now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains(
            "近 365 个完整日没有导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "没有记录不等于没导出过、也不等于数据丢失"))
    }

    // MARK: 覆盖月份（最近记录落月）

    func testCoverageMonthCounts() {
        // 18 项：窗口内 14 项，逐月
        // [2,1,1,1,1,1,1,1,1,1,1,2]（十二月跨年合并）、
        // 占 [14,7,…,7,14]%，相差 7.1 个百分点；
        // 窗口外 1 项（2025/12/17）、今天 1 项、
        // 暂无 1 项、读取失败 1 项；有记录 16 项。
        let catalog = (1...18).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 1, 10), "m2": date(2026, 1, 20),
                "m3": date(2026, 2, 15), "m4": date(2026, 3, 15),
                "m5": date(2026, 4, 15), "m6": date(2026, 5, 15),
                "m7": date(2026, 6, 15), "m8": date(2026, 7, 15),
                "m9": date(2026, 8, 15), "m10": date(2026, 9, 15),
                "m11": date(2026, 10, 15), "m12": date(2026, 11, 15),
                "m13": date(2025, 12, 20), "m14": date(2026, 12, 10),
                "m15": date(2025, 12, 17), "m16": date(2026, 12, 18, 8),
                "m18": date(2026, 12, 18, 8)
            ],
            failedIDs: ["m18"],
            now: date(2026, 12, 18))
        let result = SettingsDeepeningPhase14
            .coverageMonthCalendar(
                coverage: coverage, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(result.segments.count, 12)
        XCTAssertEqual(result.segments.map(\.metricCount),
                       [2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.segments.map(\.windowDays),
                       [31, 28, 31, 30, 31, 30,
                        31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.segments.map(\.sharePercent),
                       [14, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 14])
        XCTAssertEqual(result.totalCount, 18)
        XCTAssertEqual(result.recordedCount, 16)
        XCTAssertEqual(result.inWindowCount, 14)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "一月（窗口内 31 天）：2 项指标的最近记录停在这一月"
                + " · 占窗口内落月指标的 14%"))
        XCTAssertTrue(result.summaryLine.contains(
            "14 项的最近记录在近 365 个完整日窗口内"))
        XCTAssertTrue(result.summaryLine.contains(
            "一月至十二月都有指标的最近记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "相差 7.1 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 项的最近记录早于窗口"))
        XCTAssertTrue(result.summaryLine.contains(
            "条数与占全部比例不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains(
            "不同年份的同一个月合并计算"))
        XCTAssertTrue(result.summaryLine.contains(
            "不能倒推平时各月份的覆盖情况"))
        XCTAssertTrue(result.summaryLine.contains(
            "不说明那个月没数据、也不等于数据丢失"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于测量正常"))
    }

    func testCoverageMonthEmptyAndOutsideOnly() {
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18))
        let empty = SettingsDeepeningPhase14
            .coverageMonthCalendar(
                coverage: emptyCoverage, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.metricCount),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))
        XCTAssertTrue(empty.segments[0].lineText.contains(
            "没有指标的最近记录停在这一月"))

        // 全暂无/失败：不进落月，不给占比。
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18))
        let none = SettingsDeepeningPhase14
            .coverageMonthCalendar(
                coverage: noneCoverage, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(none.recordedCount, 0)
        XCTAssertEqual(none.noRecordCount, 2)
        XCTAssertEqual(none.readFailedCount, 1)
        XCTAssertTrue(none.summaryLine.contains(
            "都没有可用的最近记录"))
        XCTAssertTrue(none.summaryLine.contains(
            "也不等于数据丢失"))

        // 有记录但都在窗口外/今天：明说看不了分布，
        // 不报 0%。
        let outsideCoverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2025, 12, 17),
                "m2": date(2026, 12, 18, 8)
            ],
            failedIDs: [],
            now: date(2026, 12, 18))
        let outside = SettingsDeepeningPhase14
            .coverageMonthCalendar(
                coverage: outsideCoverage, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(outside.inWindowCount, 0)
        XCTAssertEqual(outside.outsideWindowCount, 1)
        XCTAssertEqual(outside.todayExcluded, 1)
        XCTAssertNil(outside.segments[0].sharePercent)
        XCTAssertTrue(outside.summaryLine.contains(
            "最近记录都不在近 365 个完整日窗口内"))
        XCTAssertTrue(outside.summaryLine.contains(
            "不说明哪个月没数据、也不等于数据丢失"))
    }
}
