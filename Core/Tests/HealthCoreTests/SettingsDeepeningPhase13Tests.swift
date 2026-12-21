import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase13Tests: XCTestCase {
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

    // MARK: 导出星期几（now = 2026-12-18 周五 12 时，
    // 窗口为 9 月 19 日至 12 月 17 日共 90 个完整日，
    // 周一至周日各 13、13、13、13、12、13、13 天）

    func testExportWeekdayCounts() {
        // 逐天次数 [3,1,1,3,1,2,1]、导出天数
        // [2,1,1,2,1,2,1]、占全部 [25,8,8,25,8,17,8]%；
        // 同日多次只算一天；窗口外/今天/未来各 1。
        let dates = [
            date(2026, 12, 14, 0), date(2026, 12, 7, 9),
            date(2026, 12, 7, 10), date(2026, 12, 15, 8),
            date(2026, 12, 16, 8), date(2026, 12, 17, 0),
            date(2026, 12, 10, 20), date(2026, 12, 10, 21),
            date(2026, 12, 11, 23), date(2026, 9, 19, 8),
            date(2026, 12, 12, 0), date(2026, 12, 13, 23),
            date(2026, 9, 18, 8), date(2026, 12, 18, 8),
            date(2026, 12, 18, 20)
        ]
        let result = SettingsDeepeningPhase13
            .exportWeekdayCalendar(
                exportDates: dates, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(result.segments.count, 7)
        XCTAssertEqual(result.segments.map(\.exportCount),
                       [3, 1, 1, 3, 1, 2, 1])
        XCTAssertEqual(result.segments.map(\.exportDays),
                       [2, 1, 1, 2, 1, 2, 1])
        XCTAssertEqual(result.segments.map(\.windowDays),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.segments.map(\.sharePercent),
                       [25, 8, 8, 25, 8, 17, 8])
        XCTAssertEqual(result.totalCount, 12)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "周一（窗口内 13 天）：导出 3 次（2 天） · 占全部 25%"))
        XCTAssertTrue(result.segments[5].lineText.contains(
            "周六（窗口内 13 天）：导出 2 次（2 天） · 占全部 17%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近 90 个完整日共导出 12 次"))
        XCTAssertTrue(result.summaryLine.contains(
            "周一至周日都有导出记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "法定节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains(
            "条数与占全部比例不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("只保留最近 20 次"))
        XCTAssertTrue(result.summaryLine.contains("不等于完整备份"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 次在近 90 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains(
            "今天的 1 次还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 条记录时间在未来"))
    }

    func testExportWeekdayBoundariesAndEmpty() {
        // 星期与窗口边界：9/19 周六窗口首日计入、
        // 9/18 窗口外、12/11 周五 23 时、12/12 周六 0 时、
        // 12/13 周日 23 时、12/14 周一 0 时、12/18 今天。
        let dates = [
            date(2026, 9, 19, 8), date(2026, 9, 18, 8),
            date(2026, 12, 11, 23), date(2026, 12, 12, 0),
            date(2026, 12, 13, 23), date(2026, 12, 14, 0),
            date(2026, 12, 18, 8)
        ]
        let result = SettingsDeepeningPhase13
            .exportWeekdayCalendar(
                exportDates: dates, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(result.segments.map(\.exportCount),
                       [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(result.segments.map(\.windowDays),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.summaryLine.contains(
            "周二、周三、周四暂无导出记录"))

        // 只有周一：其余六天逐天点名。
        let mondayOnly = SettingsDeepeningPhase13
            .exportWeekdayCalendar(
                exportDates: [date(2026, 12, 14, 8)],
                now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(mondayOnly.segments.map(\.exportCount),
                       [1, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(mondayOnly.summaryLine.contains(
            "周二、周三、周四、周五、周六、周日暂无导出记录"))
        XCTAssertTrue(mondayOnly.segments[6].lineText.contains(
            "周日（窗口内 13 天）：没有导出记录"))

        let empty = SettingsDeepeningPhase13
            .exportWeekdayCalendar(
                exportDates: [], now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains(
            "近 90 个完整日没有导出记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "没有记录不等于没导出过"))
    }

    // MARK: 覆盖星期几（最近记录落天）

    func testCoverageWeekdayCounts() {
        // 15 项：窗口内 11 项，逐天 [2,1,1,2,1,2,2]、
        // 占 [18,9,9,18,9,18,18]%；窗口外 1 项（9/18）、
        // 今天 1 项、暂无 1 项、读取失败 1 项；
        // 有记录 13 项。
        let catalog = (1...15).map { (id: "m\($0)", name: "指标\($0)") }
        let coverage = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: [
                "m1": date(2026, 12, 14, 6), "m2": date(2026, 12, 7, 8),
                "m3": date(2026, 12, 15, 11), "m4": date(2026, 12, 16, 9),
                "m5": date(2026, 12, 17, 12), "m6": date(2026, 12, 10, 17),
                "m7": date(2026, 12, 11, 18), "m8": date(2026, 9, 19, 20),
                "m9": date(2026, 12, 12, 23),
                "m10": date(2026, 12, 13, 0), "m11": date(2026, 12, 6, 5),
                "m12": date(2026, 9, 18, 8), "m13": date(2026, 12, 18, 8),
                "m15": date(2026, 12, 18, 8)
            ],
            failedIDs: ["m15"],
            now: date(2026, 12, 18))
        let result = SettingsDeepeningPhase13
            .coverageWeekdayCalendar(
                coverage: coverage, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(result.segments.count, 7)
        XCTAssertEqual(result.segments.map(\.metricCount),
                       [2, 1, 1, 2, 1, 2, 2])
        XCTAssertEqual(result.segments.map(\.windowDays),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.segments.map(\.sharePercent),
                       [18, 9, 9, 18, 9, 18, 18])
        XCTAssertEqual(result.totalCount, 15)
        XCTAssertEqual(result.recordedCount, 13)
        XCTAssertEqual(result.inWindowCount, 11)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.noRecordCount, 1)
        XCTAssertEqual(result.readFailedCount, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "周一（窗口内 13 天）：2 项指标的最近记录停在这一天"
                + " · 占窗口内落天指标的 18%"))
        XCTAssertTrue(result.summaryLine.contains(
            "11 项的最近记录在近 90 个完整日窗口内"))
        XCTAssertTrue(result.summaryLine.contains(
            "周一至周日都有指标的最近记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "1 项的最近记录早于窗口"))
        XCTAssertTrue(result.summaryLine.contains(
            "法定节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains(
            "不能倒推平时各星期的覆盖情况"))
        XCTAssertTrue(result.summaryLine.contains("不是授权开关清单"))
        XCTAssertTrue(result.summaryLine.contains(
            "没有记录不等于测量正常"))
    }

    func testCoverageWeekdayEmptyAndOutsideOnly() {
        let emptyCoverage = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [],
            now: date(2026, 12, 18))
        let empty = SettingsDeepeningPhase13
            .coverageWeekdayCalendar(
                coverage: emptyCoverage, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.metricCount),
                       [0, 0, 0, 0, 0, 0, 0])
        XCTAssertNil(empty.segments[0].sharePercent)
        XCTAssertTrue(empty.summaryLine.contains("指标目录为空"))
        XCTAssertTrue(empty.segments[0].lineText.contains(
            "没有指标的最近记录停在这一天"))

        // 全暂无/失败：不进落天，不给占比。
        let catalog = (1...3).map { (id: "m\($0)", name: "指标\($0)") }
        let noneCoverage = MetricCoverage.summarize(
            catalog: catalog, recordedAtByID: [:], failedIDs: ["m3"],
            now: date(2026, 12, 18))
        let none = SettingsDeepeningPhase13
            .coverageWeekdayCalendar(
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
        let outside = SettingsDeepeningPhase13
            .coverageWeekdayCalendar(
                coverage: outsideCoverage, now: date(2026, 12, 18),
                calendar: calendar)
        XCTAssertEqual(outside.inWindowCount, 0)
        XCTAssertEqual(outside.outsideWindowCount, 1)
        XCTAssertEqual(outside.todayExcluded, 1)
        XCTAssertNil(outside.segments[0].sharePercent)
        XCTAssertTrue(outside.summaryLine.contains(
            "最近记录都不在近 90 个完整日窗口内"))
        XCTAssertTrue(outside.summaryLine.contains(
            "不说明哪一天没数据"))
    }
}
