import XCTest
@testable import HealthCore

final class PanoramaPhase13Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始（星期归类与此无关）
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海）；
    /// 近 90 个完整日为 2026 年 9 月 19 日（周六）至
    /// 12 月 17 日（周四），周一至周日天数依次
    /// 13、13、13、13、12、13、13。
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

    /// 甲：窗口内每天零点日汇总锚点一点（90 天，锚点按
    /// 归日日期计入），另有今天/未来/窗口外各一点；
    /// 乙：11 月 3 日（周二）起每天晚 20 时一点（45 天，
    /// 周一至周日依次 6、7、7、7、6、6、6 天）
    /// 加同日晚间重复一点；丙读取失败不进分母、其点也不计数。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 9, day: 19, hour: 0,
                            count: 90)
        a.append(point(year: 2026, month: 12, day: 18, hour: 8))
        a.append(point(year: 2026, month: 12, day: 20, hour: 8))
        a.append(point(year: 2026, month: 9, day: 18, hour: 8))
        var b = dailyPoints(year: 2026, month: 11, day: 3, hour: 20,
                            count: 45)
        b.append(point(year: 2026, month: 11, day: 3, hour: 21))
        return [category("静息心率", points: a),
                category("血氧", points: b),
                category("呼吸", points: dailyPoints(
                    year: 2026, month: 12, day: 1, hour: 8, count: 5),
                    readFailed: true)]
    }

    func testCompletenessWeekday() {
        let result = PanoramaPhase13.completenessWeekdayCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.weekdays.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        // 类·天 = 甲该星期天数 + 乙该星期天数：
        // [13+6, 13+7, 13+7, 13+7, 12+6, 13+6, 13+6]。
        XCTAssertEqual(result.weekdays.map(\.categoryDays),
                       [19, 20, 20, 20, 18, 19, 19])
        XCTAssertEqual(result.weekdays.map(\.possibleCategoryDays),
                       [26, 26, 26, 26, 24, 26, 26])
        // 19/26≈73%，20/26≈77%，18/24=75%。
        XCTAssertEqual(result.weekdays.map(\.completenessPercent),
                       [73, 77, 77, 77, 75, 73, 73])
        XCTAssertEqual(result.windowPoints, 136)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["呼吸"])
        XCTAssertTrue(result.weekdays[0].line.contains(
            "周一：完整度 73%（记录 19/26 类·天，窗口内 13 天）"))
        XCTAssertTrue(result.weekdays[4].line.contains(
            "周五：完整度 75%（记录 18/24 类·天，窗口内 12 天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度最高的是周二、周三、周四（77%）、"
                + "最低的是周一、周六、周日（73%），相差 4 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
    }

    func testCoverageWeekdayPartial() {
        // 甲只有周一、周二记录（12/14、12/15），
        // 乙只有周六、周日记录（12/12、12/13）。
        let categories = [
            category("静息心率", points: [
                point(year: 2026, month: 12, day: 14, hour: 8),
                point(year: 2026, month: 12, day: 15, hour: 8)]),
            category("血氧", points: [
                point(year: 2026, month: 12, day: 12, hour: 8),
                point(year: 2026, month: 12, day: 13, hour: 8)])]
        let coverage = PanoramaPhase13.coverageWeekdayCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.weekdays.map(\.coveredCategories),
                       [1, 1, 0, 0, 0, 1, 1])
        XCTAssertEqual(coverage.weekdays.map(\.coveragePercent),
                       [50, 50, 0, 0, 0, 50, 50])
        XCTAssertEqual(coverage.weekdays[0].uncoveredNames, ["血氧"])
        XCTAssertEqual(coverage.weekdays[2].uncoveredNames,
                       ["静息心率", "血氧"])
        XCTAssertTrue(coverage.weekdays[0].line.contains(
            "周一：覆盖 1/2 类（50%）；血氧该星期暂无记录"
                + "（缺失不等于正常）"))
        XCTAssertTrue(coverage.weekdays[2].line.contains(
            "周三：2 类指标都没有记录，覆盖 0 类（缺失不等于正常）"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "覆盖最多的是周一、周二、周六、周日（1/2 类）、"
                + "最少的是周三、周四、周五（0/2 类）"))
        // 完整度：有记录的星期 1/26≈4%，其余 0%。
        let completeness = PanoramaPhase13.completenessWeekdayCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(completeness.weekdays.map(\.completenessPercent),
                       [4, 4, 0, 0, 0, 4, 4])
        XCTAssertTrue(completeness.weekdays[2].line.contains(
            "周三：近 90 个完整日里没有记录，完整度 0%"
                + "（缺失不等于正常）"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "完整度最高的是周一、周二、周六、周日（4%）、"
                + "最低的是周三、周四、周五（0%），相差 4 个百分点"))
    }

    func testAnchoredOnlyAndEmptyAndAllFailed() {
        // 真实页面形状：只有零点日汇总锚点（12/8 周二起
        // 10 天至 12/17 周四，周一至周日依次
        // 1、2、2、2、1、1、1 天），按归日日期计入，
        // 百分比照常给出。
        let anchored = [category("静息心率", points: dailyPoints(
            year: 2026, month: 12, day: 8, hour: 0, count: 10))]
        let completeness = PanoramaPhase13.completenessWeekdayCalendar(
            categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(completeness.weekdays.map(\.categoryDays),
                       [1, 2, 2, 2, 1, 1, 1])
        // 1/13≈8%，2/13≈15%，周五 1/12≈8%。
        XCTAssertEqual(completeness.weekdays.map(\.completenessPercent),
                       [8, 15, 15, 15, 8, 8, 8])
        XCTAssertEqual(completeness.windowPoints, 10)
        let coverage = PanoramaPhase13.coverageWeekdayCalendar(
            categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(coverage.weekdays.map(\.coveredCategories),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(coverage.weekdays.map(\.coveragePercent),
                       [100, 100, 100, 100, 100, 100, 100])
        XCTAssertTrue(coverage.summaryLine.contains(
            "周一至周日都覆盖 1/1 类"))
        // 空态：百分比 nil、明说暂不能判断，不报 0%。
        let empty = PanoramaPhase13.completenessWeekdayCalendar(
            categories: [category("静息心率", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(empty.weekdays.map(\.completenessPercent),
                       [nil, nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断"))
        XCTAssertTrue(empty.summaryLine.contains("不等于没有记录"))
        let emptyCoverage = PanoramaPhase13.coverageWeekdayCalendar(
            categories: [category("静息心率", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(emptyCoverage.weekdays.map(\.coveragePercent),
                       [nil, nil, nil, nil, nil, nil, nil])
        // 全读取失败：不进分母、暂不能判断。
        let failed = PanoramaPhase13.completenessWeekdayCalendar(
            categories: [category("静息心率", points: dailyPoints(
                year: 2026, month: 12, day: 1, hour: 8, count: 5),
                readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(failed.weekdays.map(\.completenessPercent),
                       [nil, nil, nil, nil, nil, nil, nil])
        XCTAssertEqual(failed.windowPoints, 0)
        XCTAssertEqual(failed.readFailedCategoryNames, ["静息心率"])
        XCTAssertTrue(failed.summaryLine.contains("读取失败"))
    }

    func testWindowAndWeekdayBoundaries() {
        // 9/19 周六为窗口首日，9/18 周五窗口外，
        // 12/17 周四窗口末日，12/18 今天与未来
        // 排除，NaN 剔除不计数。
        let categories = [category("静息心率", points: [
            point(year: 2026, month: 9, day: 19, hour: 0),
            point(year: 2026, month: 9, day: 18, hour: 8),
            point(year: 2026, month: 12, day: 17, hour: 23, minute: 59),
            point(year: 2026, month: 12, day: 18, hour: 0),
            point(year: 2026, month: 12, day: 25, hour: 8),
            point(year: 2026, month: 12, day: 16, hour: 8,
                  value: .nan)])]
        let result = PanoramaPhase13.completenessWeekdayCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(result.weekdays.map(\.categoryDays),
                       [0, 0, 0, 1, 0, 1, 0])
        XCTAssertEqual(result.windowPoints, 2)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        // 周四、周六各 1/13≈8%，其余星期 0%。
        XCTAssertEqual(result.weekdays.map(\.completenessPercent),
                       [0, 0, 0, 8, 0, 8, 0])
    }
}
