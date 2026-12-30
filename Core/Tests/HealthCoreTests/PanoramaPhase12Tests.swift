import XCTest
@testable import HealthCore

final class PanoramaPhase12Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始（周末判定与此无关）
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海）；
    /// 近 90 个完整日为 2026 年 9 月 19 日（周六）至
    /// 12 月 17 日（周四），其中工作日 64 天、周末 26 天。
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
    /// 工作日 33 天、周末 12 天）加同日晚间重复一点；
    /// 丙读取失败不进分母、其点也不计数。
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

    func testCompletenessWeekdayWeekend() {
        let result = PanoramaPhase12.completenessDayKindCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.dayKinds.map(\.daysInWindow), [64, 26])
        // 工作日 (64+33)/(2×64)=97/128≈76%，
        // 周末 (26+12)/(2×26)=38/52≈73%。
        XCTAssertEqual(result.dayKinds.map(\.categoryDays), [97, 38])
        XCTAssertEqual(result.dayKinds.map(\.possibleCategoryDays),
                       [128, 52])
        XCTAssertEqual(result.dayKinds.map(\.completenessPercent),
                       [76, 73])
        XCTAssertEqual(result.windowPoints, 136)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["呼吸"])
        XCTAssertTrue(result.dayKinds[0].line.contains(
            "工作日（周一至周五）：完整度 76%（记录 97/128 类·天，窗口内 64 天）"))
        XCTAssertTrue(result.dayKinds[1].line.contains(
            "周末（周六、周日）：完整度 73%（记录 38/52 类·天，窗口内 26 天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "工作日完整度 76%、周末 73%，工作日高 3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
    }

    func testCoverageWeekdayWeekendPartial() {
        // 甲只有工作日记录（12/14 周一、12/15 周二），
        // 乙只有周末记录（12/12 周六、12/13 周日）。
        let categories = [
            category("静息心率", points: [
                point(year: 2026, month: 12, day: 14, hour: 8),
                point(year: 2026, month: 12, day: 15, hour: 8)]),
            category("血氧", points: [
                point(year: 2026, month: 12, day: 12, hour: 8),
                point(year: 2026, month: 12, day: 13, hour: 8)])]
        let coverage = PanoramaPhase12.coverageDayKindCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.dayKinds.map(\.coveredCategories), [1, 1])
        XCTAssertEqual(coverage.dayKinds.map(\.coveragePercent), [50, 50])
        XCTAssertEqual(coverage.dayKinds[0].uncoveredNames, ["血氧"])
        XCTAssertEqual(coverage.dayKinds[1].uncoveredNames, ["静息心率"])
        XCTAssertTrue(coverage.dayKinds[0].line.contains(
            "覆盖 1/2 类（50%）；血氧该边暂无记录（缺失不等于正常）"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "工作日覆盖 1/2 类、周末覆盖 1/2 类，两边相同"))
        // 完整度：工作日 2/128≈2%，周末 2/52≈4%，周末高 2 个百分点。
        let completeness = PanoramaPhase12.completenessDayKindCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(completeness.dayKinds.map(\.completenessPercent),
                       [2, 4])
        XCTAssertTrue(completeness.summaryLine.contains(
            "工作日完整度 2%、周末 4%，周末高 2 个百分点"))
    }

    func testAnchoredOnlyAndEmptyAndAllFailed() {
        // 真实页面形状：只有零点日汇总锚点（12/8 周二起
        // 10 天至 12/17 周四，工作日 8 天、周末 2 天），
        // 按归日日期计入，百分比照常给出。
        let anchored = [category("静息心率", points: dailyPoints(
            year: 2026, month: 12, day: 8, hour: 0, count: 10))]
        let completeness = PanoramaPhase12.completenessDayKindCalendar(
            categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(completeness.dayKinds.map(\.categoryDays), [8, 2])
        // 8/64=12.5% 四舍五入 13%，2/26≈8%。
        XCTAssertEqual(completeness.dayKinds.map(\.completenessPercent),
                       [13, 8])
        XCTAssertEqual(completeness.windowPoints, 10)
        let coverage = PanoramaPhase12.coverageDayKindCalendar(
            categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(coverage.dayKinds.map(\.coveredCategories), [1, 1])
        XCTAssertEqual(coverage.dayKinds.map(\.coveragePercent),
                       [100, 100])
        // 空态：百分比 nil、明说暂不能判断，不报 0%。
        let empty = PanoramaPhase12.completenessDayKindCalendar(
            categories: [category("静息心率", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(empty.dayKinds.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断"))
        XCTAssertTrue(empty.summaryLine.contains("不等于没有记录"))
        let emptyCoverage = PanoramaPhase12.coverageDayKindCalendar(
            categories: [category("静息心率", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(emptyCoverage.dayKinds.map(\.coveragePercent),
                       [nil, nil])
        // 全读取失败：不进分母、暂不能判断。
        let failed = PanoramaPhase12.completenessDayKindCalendar(
            categories: [category("静息心率", points: dailyPoints(
                year: 2026, month: 12, day: 1, hour: 8, count: 5),
                readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(failed.dayKinds.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertEqual(failed.windowPoints, 0)
        XCTAssertEqual(failed.readFailedCategoryNames, ["静息心率"])
        XCTAssertTrue(failed.summaryLine.contains("读取失败"))
    }

    func testWindowAndWeekendBoundaries() {
        // 9/19 周六为窗口首日（周末），9/18 周五窗口外，
        // 12/17 周四窗口末日（工作日），12/18 今天与未来
        // 排除，NaN 剔除不计数。
        let categories = [category("静息心率", points: [
            point(year: 2026, month: 9, day: 19, hour: 0),
            point(year: 2026, month: 9, day: 18, hour: 8),
            point(year: 2026, month: 12, day: 17, hour: 23, minute: 59),
            point(year: 2026, month: 12, day: 18, hour: 0),
            point(year: 2026, month: 12, day: 25, hour: 8),
            point(year: 2026, month: 12, day: 16, hour: 8,
                  value: .nan)])]
        let result = PanoramaPhase12.completenessDayKindCalendar(
            categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(result.dayKinds.map(\.categoryDays), [1, 1])
        XCTAssertEqual(result.windowPoints, 2)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        // 工作日 1/64≈2%，周末 1/26≈4%。
        XCTAssertEqual(result.dayKinds.map(\.completenessPercent), [2, 4])
    }
}
