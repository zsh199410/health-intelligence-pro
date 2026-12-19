import XCTest
@testable import HealthCore

final class PanoramaPhase5Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海），本周自 12 月 14 日周一起。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(year: Int, month: Int, day: Int,
                       value: Double = 60) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12))!, value: value)
    }

    /// 自起始日起连续 count 天各一点。
    private func dailyPoints(year: Int, month: Int, day: Int,
                             count: Int) -> [TrendPoint] {
        let start = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12))!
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

    func testCompletenessCalendarWeeklyPercent() {
        // 甲：12-7…18 共 12 天（同日重复、未来点不计）；乙：12-10、11
        // 两天；丙读取失败不进分母。
        var a = dailyPoints(year: 2026, month: 12, day: 7, count: 12)
        a.append(point(year: 2026, month: 12, day: 18, value: 61))
        a.append(point(year: 2026, month: 12, day: 20, value: 61))
        let b = [point(year: 2026, month: 12, day: 10),
                 point(year: 2026, month: 12, day: 11)]
        let result = PanoramaPhase5.completenessCalendar(
            categories: [category("静息心率", points: a),
                         category("血氧", points: b),
                         category("腕温", points: [], readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 8)
        XCTAssertEqual(result.weeks[0].weekStart,
                       calendar.date(from: DateComponents(
                           year: 2026, month: 10, day: 26))!)
        // 最近完整周 12-7 起：记录 9/14 类·天 = 64%，甲每天都有。
        let lastWeek = result.weeks[6]
        XCTAssertEqual(lastWeek.elapsedDays, 7)
        XCTAssertEqual(lastWeek.categoryDays, 9)
        XCTAssertEqual(lastWeek.possibleCategoryDays, 14)
        XCTAssertEqual(lastWeek.completenessPercent, 64)
        XCTAssertEqual(lastWeek.fullCategories, 1)
        XCTAssertEqual(lastWeek.emptyCategories, 0)
        XCTAssertTrue(lastWeek.line.contains("12月7日起一周"))
        XCTAssertTrue(lastWeek.line.contains("完整度 64%"))
        XCTAssertTrue(lastWeek.line.contains("记录 9/14 类·天"))
        // 本周至今已过 5 天：记录 5/10 类·天 = 50%，乙暂无。
        let current = result.weeks[7]
        XCTAssertTrue(current.isCurrentWeek)
        XCTAssertEqual(current.elapsedDays, 5)
        XCTAssertEqual(current.categoryDays, 5)
        XCTAssertEqual(current.possibleCategoryDays, 10)
        XCTAssertEqual(current.completenessPercent, 50)
        XCTAssertEqual(current.fullCategories, 1)
        XCTAssertEqual(current.emptyCategories, 1)
        XCTAssertTrue(current.line.contains("本周至今（12月14日起，已过 5 天）"))
        XCTAssertTrue(current.line.contains("不与整周直接比"))
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        // 此前 4 个完整周都无记录：平均 0%，差 +64 个百分点。
        XCTAssertTrue(result.summaryLine.contains("最近一个完整周 64%"))
        XCTAssertTrue(result.summaryLine.contains("此前 4 个完整周平均约 0%"))
        XCTAssertTrue(result.summaryLine.contains("+64 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("记录更齐了"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
    }

    func testCompletenessCloseToPriorWeeks() {
        // 单类每周记 4 天（57%）：最近完整周与此前 4 周平均相同。
        let points = dailyPoints(year: 2026, month: 11, day: 9, count: 4)
            + dailyPoints(year: 2026, month: 11, day: 16, count: 4)
            + dailyPoints(year: 2026, month: 11, day: 23, count: 4)
            + dailyPoints(year: 2026, month: 11, day: 30, count: 4)
            + dailyPoints(year: 2026, month: 12, day: 7, count: 4)
        let result = PanoramaPhase5.completenessCalendar(
            categories: [category("HRV", points: points)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks[6].completenessPercent, 57)
        XCTAssertTrue(result.summaryLine.contains("最近一个完整周 57%"))
        XCTAssertTrue(result.summaryLine.contains("此前 4 个完整周平均约 57%"))
        XCTAssertTrue(result.summaryLine.contains("0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("基本接近"))
    }

    func testCompletenessEmptyAndAllReadFailed() {
        // 甲暂无记录、乙最近记录 11-1（在 5 个完整周窗外）：
        // 近 5 个完整周都无记录，明说缺失不等于正常。
        let result = PanoramaPhase5.completenessCalendar(
            categories: [category("静息心率", points: []),
                         category("HRV", points: [
                             point(year: 2026, month: 11, day: 1)])],
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks[7].completenessPercent, 0)
        XCTAssertEqual(result.weeks[7].emptyCategories, 2)
        XCTAssertTrue(result.weeks[7].line.contains("2 类指标都没有记录"))
        XCTAssertTrue(result.weeks[7].line.contains("缺失不等于正常"))
        XCTAssertTrue(result.summaryLine.contains("近 5 个完整周都暂无记录"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))

        // 全部读取失败：完整度为 nil，不判断，不等于没有记录。
        let failed = PanoramaPhase5.completenessCalendar(
            categories: [category("血氧", points: [], readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertNil(failed.weeks[7].completenessPercent)
        XCTAssertEqual(failed.weeks[7].possibleCategoryDays, 0)
        XCTAssertTrue(failed.weeks[7].line.contains("暂不能判断完整度"))
        XCTAssertTrue(failed.summaryLine.contains("暂不能判断记录完整度"))
        XCTAssertTrue(failed.summaryLine.contains("不等于没有记录"))
    }

    func testCompletenessCurrentWeekMonday() {
        // 周一当天：本周已过 1 天，分母只算 1 天。
        let monday = calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 14, hour: 12))!
        let result = PanoramaPhase5.completenessCalendar(
            categories: [category("静息心率", points: [
                             point(year: 2026, month: 12, day: 14)]),
                         category("血氧", points: [])],
            now: monday, calendar: calendar)
        let current = result.weeks[7]
        XCTAssertEqual(current.elapsedDays, 1)
        XCTAssertEqual(current.categoryDays, 1)
        XCTAssertEqual(current.possibleCategoryDays, 2)
        XCTAssertEqual(current.completenessPercent, 50)
        XCTAssertTrue(current.line.contains("已过 1 天"))
    }

    func testAgeDistributionBandsAndMedian() {
        // 年龄依次 0、1、3、7、30、31 天 + 暂无 + 读取失败；
        // 年龄 0 的一类另有未来点，不计。
        let result = PanoramaPhase5.ageDistribution(
            categories: [
                category("静息心率", points: [
                    point(year: 2026, month: 12, day: 18),
                    point(year: 2026, month: 12, day: 20)]),
                category("HRV", points: [
                    point(year: 2026, month: 12, day: 17)]),
                category("血氧", points: [
                    point(year: 2026, month: 12, day: 15)]),
                category("呼吸", points: [
                    point(year: 2026, month: 12, day: 11)]),
                category("腕温", points: [
                    point(year: 2026, month: 11, day: 18)]),
                category("主睡眠", points: [
                    point(year: 2026, month: 11, day: 17)]),
                category("步数", points: []),
                category("活动能量", points: [], readFailed: true),
            ], now: now, calendar: calendar)
        XCTAssertEqual(result.bands.map(\.count), [1, 2, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.bands[0].names, ["静息心率"])
        XCTAssertEqual(result.bands[1].names, ["HRV", "血氧"])
        XCTAssertTrue(result.bands[1].line.contains("昨天至 3 天前：2 类"))
        XCTAssertEqual(result.bands[5].names, ["步数"])
        XCTAssertEqual(result.bands[6].names, ["活动能量"])
        // 年龄 [0,1,3,7,30,31] 中位数 (3+7)/2 = 5。
        XCTAssertEqual(result.medianAgeDays, 5)
        XCTAssertEqual(result.oldestName, "主睡眠")
        XCTAssertEqual(result.oldestAgeDays, 31)
        XCTAssertTrue(result.summaryLine.contains("中位数 5 天"))
        XCTAssertTrue(result.summaryLine.contains("最久没更新的是主睡眠（31 天前）"))
        XCTAssertTrue(result.summaryLine.contains("步数暂无记录"))
        XCTAssertTrue(result.summaryLine.contains("缺失不等于正常"))
        XCTAssertTrue(result.summaryLine.contains("活动能量本轮读取失败"))
        XCTAssertTrue(result.summaryLine.contains("不代表身体好坏"))
    }

    func testAgeDistributionEmptyAndAllReadFailed() {
        // 都暂无记录：中位数 nil，明说缺失不等于正常。
        let empty = PanoramaPhase5.ageDistribution(
            categories: [category("静息心率", points: []),
                         category("HRV", points: [
                             point(year: 2026, month: 12, day: 25)])],
            now: now, calendar: calendar)
        XCTAssertEqual(empty.bands.map(\.count), [0, 0, 0, 0, 0, 2, 0])
        XCTAssertNil(empty.medianAgeDays)
        XCTAssertNil(empty.oldestName)
        XCTAssertTrue(empty.summaryLine.contains("各类都暂无记录"))
        XCTAssertTrue(empty.summaryLine.contains("缺失不等于正常"))

        // 全部读取失败：单独成态，不等于没有记录。
        let failed = PanoramaPhase5.ageDistribution(
            categories: [category("血氧", points: [], readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(failed.bands[6].count, 1)
        XCTAssertNil(failed.medianAgeDays)
        XCTAssertTrue(failed.summaryLine.contains("暂不能判断新旧"))
        XCTAssertTrue(failed.summaryLine.contains("不等于没有记录"))

        // 无指标输入。
        let none = PanoramaPhase5.ageDistribution(
            categories: [], now: now, calendar: calendar)
        XCTAssertEqual(none.bands.map(\.count), [0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(none.summaryLine.contains("没有可统计的指标"))
    }
}
