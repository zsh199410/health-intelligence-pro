import XCTest
@testable import HealthCore

final class PanoramaPhase14Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海）；
    /// 近 365 个完整日为 2025 年 12 月 18 日至
    /// 2026 年 12 月 17 日，一月至十二月天数依次
    /// 31、28、31、30、31、30、31、31、30、31、30、31
    /// （十二月为去年 14 天 + 今年 17 天跨年合并）。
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

    /// 甲：窗口内每天零点日汇总锚点一点（365 天，锚点按
    /// 归日日期计入），另有今天/未来/窗口外各一点；
    /// 乙：2026 年 7 月 1 日起每天晚 20 时一点（170 天
    /// 至 12 月 17 日）加同日晚间重复一点；
    /// 丙读取失败不进分母、其点也不计数。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2025, month: 12, day: 18, hour: 0,
                            count: 365)
        a.append(point(year: 2026, month: 12, day: 18, hour: 8))
        a.append(point(year: 2026, month: 12, day: 20, hour: 8))
        a.append(point(year: 2025, month: 12, day: 17, hour: 8))
        var b = dailyPoints(year: 2026, month: 7, day: 1, hour: 20,
                            count: 170)
        b.append(point(year: 2026, month: 7, day: 1, hour: 21))
        return [category("静息心率", points: a),
                category("血氧", points: b),
                category("呼吸", points: dailyPoints(
                    year: 2026, month: 12, day: 1, hour: 8, count: 5),
                    readFailed: true)]
    }

    func testCompletenessMonth() {
        let result = PanoramaPhase14.completenessMonthCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        // 类·天 = 甲该月天数 + 乙该月天数，十二月乙只有
        // 今年 17 天：31+17=48。
        XCTAssertEqual(result.months.map(\.categoryDays),
                       [31, 28, 31, 30, 31, 30, 62, 62, 60, 62, 60, 48])
        XCTAssertEqual(result.months.map(\.possibleCategoryDays),
                       [62, 56, 62, 60, 62, 60, 62, 62, 60, 62, 60, 62])
        // 一至六月 50%，七至十一月 100%，48/62≈77%。
        XCTAssertEqual(result.months.map(\.completenessPercent),
                       [50, 50, 50, 50, 50, 50, 100, 100, 100, 100, 100, 77])
        XCTAssertEqual(result.windowPoints, 536)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["呼吸"])
        XCTAssertTrue(result.months[0].line.contains(
            "1月：完整度 50%（记录 31/62 类·天，窗口内 31 天）"))
        XCTAssertTrue(result.months[11].line.contains(
            "12月：完整度 77%（记录 48/62 类·天，窗口内 31 天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度最高的是7月、8月、9月、10月、11月（100%）、"
                + "最低的是1月、2月、3月、4月、5月、6月（50%），"
                + "相差 50 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("主睡眠只读近 186 天"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
    }

    func testCoverageMonthPartial() {
        // 甲只有一月记录，乙只有十二月记录。
        let categories = [
            category("静息心率", points: [
                point(year: 2026, month: 1, day: 10, hour: 8)]),
            category("血氧", points: [
                point(year: 2026, month: 12, day: 10, hour: 8)])]
        let coverage = PanoramaPhase14.coverageMonthCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.months.map(\.coveredCategories),
                       [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertEqual(coverage.months.map(\.coveragePercent),
                       [50, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 50])
        XCTAssertEqual(coverage.months[0].uncoveredNames, ["血氧"])
        XCTAssertEqual(coverage.months[1].uncoveredNames,
                       ["静息心率", "血氧"])
        XCTAssertTrue(coverage.months[0].line.contains(
            "1月：覆盖 1/2 类（50%）；血氧该月暂无记录"
                + "（缺失不等于正常）"))
        XCTAssertTrue(coverage.months[1].line.contains(
            "2月：2 类指标都没有记录，覆盖 0 类（缺失不等于正常）"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "覆盖最多的是1月、12月（1/2 类）、"
                + "最少的是2月、3月、4月、5月、6月、7月、8月、"
                + "9月、10月、11月（0/2 类）"))
        // 完整度：一月、十二月各 1/62≈2%，其余 0%。
        let completeness = PanoramaPhase14.completenessMonthCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(completeness.months.map(\.completenessPercent),
                       [2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertTrue(completeness.months[1].line.contains(
            "2月：近 365 个完整日里没有记录，完整度 0%"
                + "（缺失不等于正常）"))
    }

    func testAnchoredOnlyAndEmptyAndAllFailed() {
        // 真实页面形状：只有零点日汇总锚点（12/8 起
        // 10 天至 12/17），按归日日期计入十二月，
        // 百分比照常给出，其余月份 0%。
        let anchored = [category("静息心率", points: dailyPoints(
            year: 2026, month: 12, day: 8, hour: 0, count: 10))]
        let completeness = PanoramaPhase14.completenessMonthCalendar(
            categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(completeness.months.map(\.categoryDays),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 10])
        // 10/31≈32%。
        XCTAssertEqual(completeness.months.map(\.completenessPercent),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 32])
        XCTAssertEqual(completeness.windowPoints, 10)
        let coverage = PanoramaPhase14.coverageMonthCalendar(
            categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(coverage.months.map(\.coveredCategories),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertEqual(coverage.months.map(\.coveragePercent),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 100])
        // 空态：百分比 nil、明说暂不能判断，不报 0%。
        let empty = PanoramaPhase14.completenessMonthCalendar(
            categories: [category("静息心率", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(empty.months.map(\.completenessPercent),
                       Array(repeating: nil, count: 12))
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断"))
        XCTAssertTrue(empty.summaryLine.contains("不等于没有记录"))
        let emptyCoverage = PanoramaPhase14.coverageMonthCalendar(
            categories: [category("静息心率", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(emptyCoverage.months.map(\.coveragePercent),
                       Array(repeating: nil, count: 12))
        // 全读取失败：不进分母、暂不能判断。
        let failed = PanoramaPhase14.completenessMonthCalendar(
            categories: [category("静息心率", points: dailyPoints(
                year: 2026, month: 12, day: 1, hour: 8, count: 5),
                readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(failed.months.map(\.completenessPercent),
                       Array(repeating: nil, count: 12))
        XCTAssertEqual(failed.windowPoints, 0)
        XCTAssertEqual(failed.readFailedCategoryNames, ["静息心率"])
        XCTAssertTrue(failed.summaryLine.contains("读取失败"))
    }

    func testWindowAndMonthBoundaries() {
        // 2025/12/18 为窗口首日，2025/12/17 窗口外，
        // 2026/12/17 窗口末日，12/18 今天与未来
        // 排除，NaN 剔除不计数；去年与今年十二月
        // 合并同组，共 2 天。
        let categories = [category("静息心率", points: [
            point(year: 2025, month: 12, day: 18, hour: 0),
            point(year: 2025, month: 12, day: 17, hour: 8),
            point(year: 2026, month: 12, day: 17, hour: 23, minute: 59),
            point(year: 2026, month: 12, day: 18, hour: 0),
            point(year: 2026, month: 12, day: 25, hour: 8),
            point(year: 2026, month: 12, day: 16, hour: 8,
                  value: .nan)])]
        let result = PanoramaPhase14.completenessMonthCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.categoryDays),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(result.windowPoints, 2)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        // 十二月 2/31≈6%，其余月份 0%。
        XCTAssertEqual(result.months.map(\.completenessPercent),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 6])
    }
}
