import XCTest
@testable import HealthCore

final class PanoramaPhase11Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海）；
    /// 近 90 个完整日为 2026 年 9 月 19 日至 12 月 17 日。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(year: Int, month: Int, day: Int, hour: Int,
                       minute: Int = 0, value: Double = 60) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour,
            minute: minute))!, value: value)
    }

    /// 自起始日起连续 count 天、每天同一时刻各一点。
    private func dailyPoints(year: Int, month: Int, day: Int, hour: Int,
                             count: Int) -> [TrendPoint] {
        let start = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour))!
        return (0..<count).map {
            TrendPoint(recordedAt: calendar.date(
                byAdding: .day, value: $0, to: start)!, value: 60)
        }
    }

    private func category(_ name: String, points: [TrendPoint],
                          readFailed: Bool = false)
        -> PanoramaDeepening.CategoryInput {
        .init(name: name, points: points, readFailed: readFailed,
              formatValue: { "\(Int($0.rounded()))" })
    }

    /// 甲：窗口内每天晨 8 时一点（90 天），另有 10 个零点
    /// 日汇总锚点、今天/未来/窗口外各一点；乙：11 月 3 日起
    /// 每天晚 20 时一点（45 天）加同日晚间重复一点；
    /// 丙读取失败不进分母、其点也不计数。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 9, day: 19, hour: 8,
                            count: 90)
        a += dailyPoints(year: 2026, month: 12, day: 8, hour: 0,
                         count: 10)
        a.append(point(year: 2026, month: 12, day: 18, hour: 8))
        a.append(point(year: 2026, month: 12, day: 20, hour: 8))
        a.append(point(year: 2026, month: 9, day: 18, hour: 8))
        var b = dailyPoints(year: 2026, month: 11, day: 3, hour: 20,
                            count: 45)
        b.append(point(year: 2026, month: 11, day: 3, hour: 21))
        return [category("静息心率", points: a),
                category("血氧", points: b),
                category("腕温", points: [
                    point(year: 2026, month: 12, day: 17, hour: 8)],
                    readFailed: true)]
    }

    func testCompletenessDaypartCalendar() {
        let result = PanoramaPhase11.completenessDaypartCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.daypart),
                       [.morning, .afternoon, .evening, .night])
        // 应有 2 类 × 90 天 = 180 类·天；晨 90、晚 45
        // （同日晚间重复点不重复计天），午、夜为 0。
        XCTAssertEqual(result.dayparts.map(\.categoryDays),
                       [90, 0, 45, 0])
        XCTAssertEqual(result.dayparts.map(\.possibleCategoryDays),
                       [180, 180, 180, 180])
        XCTAssertEqual(result.dayparts.map(\.completenessPercent),
                       [50, 0, 25, 0])
        // 带时刻点 90+45+1=136；零点锚点 10 单列排除，
        // 不算夜间；今天/未来/窗口外共 3 点排除。
        XCTAssertEqual(result.timestampedPoints, 136)
        XCTAssertEqual(result.dayAnchoredPoints, 10)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertTrue(result.dayparts[0].line.contains("完整度 50%"))
        XCTAssertTrue(result.dayparts[0].line.contains(
            "记录 90/180 类·天"))
        XCTAssertTrue(result.dayparts[1].line.contains("完整度 0%"))
        XCTAssertTrue(result.dayparts[1].line.contains("缺失不等于正常"))
        XCTAssertTrue(result.summaryLine.contains(
            "记录最集中在晨（6–12时）（50%）"))
        XCTAssertTrue(result.summaryLine.contains(
            "夜（0–6时）暂无带时刻的记录"))
        XCTAssertTrue(result.summaryLine.contains("10 个日汇总点"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
    }

    func testCoverageDaypartCalendar() {
        // 甲晨、夜有记录，乙午、晚有记录，丙无记录：
        // 四个时段各覆盖 1/3 类（33%）。
        let result = PanoramaPhase11.coverageDaypartCalendar(
            categories: [
                category("静息心率", points: [
                    point(year: 2026, month: 12, day: 17, hour: 8),
                    point(year: 2026, month: 12, day: 17, hour: 2)]),
                category("血氧", points: [
                    point(year: 2026, month: 12, day: 16, hour: 13),
                    point(year: 2026, month: 12, day: 17, hour: 20)]),
                category("HRV", points: []),
            ], now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.coveredCategories),
                       [1, 1, 1, 1])
        XCTAssertEqual(result.dayparts.map(\.coveragePercent),
                       [33, 33, 33, 33])
        XCTAssertEqual(result.dayparts[0].uncoveredNames, ["血氧", "HRV"])
        XCTAssertEqual(result.dayparts[1].uncoveredNames,
                       ["静息心率", "HRV"])
        XCTAssertEqual(result.dayparts[3].uncoveredNames, ["血氧", "HRV"])
        XCTAssertTrue(result.dayparts[0].line.contains(
            "覆盖 1/3 类（33%）"))
        XCTAssertTrue(result.dayparts[0].line.contains(
            "血氧、HRV该时段暂无记录"))
        XCTAssertTrue(result.summaryLine.contains("覆盖最广（1/3 类）"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))

        // 只有甲晨间有记录：其余时段覆盖 0 类并明说缺失
        // 不等于正常，汇总报晨覆盖最广。
        let partial = PanoramaPhase11.coverageDaypartCalendar(
            categories: [
                category("静息心率", points: [
                    point(year: 2026, month: 12, day: 17, hour: 8)]),
                category("血氧", points: []),
            ], now: now, calendar: calendar)
        XCTAssertEqual(partial.dayparts.map(\.coveredCategories),
                       [1, 0, 0, 0])
        XCTAssertTrue(partial.dayparts[1].line.contains("覆盖 0 类"))
        XCTAssertTrue(partial.dayparts[1].line.contains("缺失不等于正常"))
        XCTAssertTrue(partial.summaryLine.contains(
            "晨（6–12时）覆盖最广（1/2 类）"))
    }

    func testDayAnchoredOnlyEmptyAndAllReadFailed() {
        // 真实页面现状：全是零点锚定的日汇总点。时段分布
        // 暂不能判断、百分比为 nil，绝不把锚点算成夜间。
        let anchoredOnly = [
            category("静息心率", points: dailyPoints(
                year: 2026, month: 12, day: 8, hour: 0, count: 10)),
            category("血氧", points: dailyPoints(
                year: 2026, month: 12, day: 13, hour: 0, count: 5)),
        ]
        let completeness = PanoramaPhase11.completenessDaypartCalendar(
            categories: anchoredOnly, now: now, calendar: calendar)
        XCTAssertEqual(completeness.timestampedPoints, 0)
        XCTAssertEqual(completeness.dayAnchoredPoints, 15)
        XCTAssertEqual(completeness.dayparts.map(\.categoryDays),
                       [0, 0, 0, 0])
        XCTAssertEqual(completeness.dayparts.map(\.completenessPercent),
                       [nil, nil, nil, nil])
        XCTAssertTrue(completeness.dayparts[3].line.contains(
            "暂不能判断该时段完整度"))
        XCTAssertTrue(completeness.dayparts[3].line.contains(
            "不算夜间记录"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "暂无带时刻的记录点"))
        XCTAssertTrue(completeness.summaryLine.contains("15 个日汇总点"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "更不等于夜间测的"))
        let coverage = PanoramaPhase11.coverageDaypartCalendar(
            categories: anchoredOnly, now: now, calendar: calendar)
        XCTAssertEqual(coverage.dayparts.map(\.coveragePercent),
                       [nil, nil, nil, nil])
        XCTAssertTrue(coverage.summaryLine.contains(
            "暂不能判断各时段覆盖到几类"))
        XCTAssertTrue(coverage.summaryLine.contains("不是健康分数"))

        // 完全无记录：同样暂不能判断，且不提日汇总点。
        let empty = PanoramaPhase11.completenessDaypartCalendar(
            categories: [category("静息心率", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(empty.dayAnchoredPoints, 0)
        XCTAssertTrue(empty.summaryLine.contains("暂无带时刻的记录点"))
        XCTAssertFalse(empty.summaryLine.contains("日汇总点"))

        // 全部读取失败：百分比为 nil，不判断，不等于没有记录。
        let failed = [category("血氧", points: [], readFailed: true)]
        let failedCompleteness =
            PanoramaPhase11.completenessDaypartCalendar(
                categories: failed, now: now, calendar: calendar)
        XCTAssertEqual(failedCompleteness.dayparts
            .map(\.completenessPercent), [nil, nil, nil, nil])
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "本轮指标读取失败"))
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "不等于没有记录"))
        let failedCoverage = PanoramaPhase11.coverageDaypartCalendar(
            categories: failed, now: now, calendar: calendar)
        XCTAssertTrue(failedCoverage.summaryLine.contains(
            "暂不能判断各时段覆盖到几类"))
    }

    func testDaypartAndWindowBoundaries() {
        // 时段边界：6:00 晨、11:59 晨、12:00 午、18:00 晚、
        // 23:59 晚、0:30 与 5:59 夜（同日同时段算一天）；
        // 0:00 整为日汇总锚点单列。窗口边界：9 月 19 日
        // （窗口首日）计入，9 月 18 日、今天、未来排除；
        // 非有限值剔除不计数。
        let points = [
            point(year: 2026, month: 9, day: 19, hour: 6),
            point(year: 2026, month: 12, day: 16, hour: 11, minute: 59),
            point(year: 2026, month: 12, day: 17, hour: 12),
            point(year: 2026, month: 12, day: 17, hour: 18),
            point(year: 2026, month: 12, day: 16, hour: 23, minute: 59),
            point(year: 2026, month: 12, day: 17, hour: 0, minute: 30),
            point(year: 2026, month: 12, day: 17, hour: 5, minute: 59),
            point(year: 2026, month: 12, day: 17, hour: 0),
            point(year: 2026, month: 9, day: 18, hour: 8),
            point(year: 2026, month: 12, day: 18, hour: 8),
            point(year: 2026, month: 12, day: 19, hour: 8),
            point(year: 2026, month: 12, day: 17, hour: 9,
                  value: .nan),
        ]
        let categories = [category("静息心率", points: points)]
        let completeness = PanoramaPhase11.completenessDaypartCalendar(
            categories: categories, now: now, calendar: calendar)
        // 类·天晨 2、午 1、晚 2、夜 1；应有 1×90=90，
        // 百分比 2/90≈2%、1/90≈1%。
        XCTAssertEqual(completeness.dayparts.map(\.categoryDays),
                       [2, 1, 2, 1])
        XCTAssertEqual(completeness.dayparts.map(\.completenessPercent),
                       [2, 1, 2, 1])
        XCTAssertEqual(completeness.timestampedPoints, 7)
        XCTAssertEqual(completeness.dayAnchoredPoints, 1)
        XCTAssertEqual(completeness.outsideWindowPoints, 3)
        let coverage = PanoramaPhase11.coverageDaypartCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.dayparts.map(\.coveredCategories),
                       [1, 1, 1, 1])
        XCTAssertEqual(coverage.dayparts.map(\.coveragePercent),
                       [100, 100, 100, 100])
        XCTAssertTrue(coverage.dayparts[3].line.contains(
            "覆盖 1/1 类（100%）"))
    }
}
