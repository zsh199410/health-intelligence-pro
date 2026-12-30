import XCTest
@testable import HealthCore

final class PanoramaDeepeningPhase18Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）；
    /// 近21天为 2026 年 11 月 27 日至 12 月 17 日，
    /// 此前21天为 2026 年 11 月 6 日至 11 月 26 日，
    /// 今天不进窗口。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12, minute: 0))!
    }

    private func point(year: Int, month: Int, day: Int, hour: Int,
                       minute: Int, value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour,
            minute: minute))!, value: value)
    }

    /// 自起始日起连续 count 天、每天同一时刻各一点。
    private func dailyPoints(year: Int, month: Int, day: Int, hour: Int,
                             count: Int) -> [TrendPoint] {
        let start = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour,
            minute: 0))!
        return (0..<count).map {
            TrendPoint(recordedAt: calendar.date(
                byAdding: .day, value: $0, to: start)!, value: 60)
        }
    }

    private func category(name: String, points: [TrendPoint],
                          readFailed: Bool)
        -> PanoramaDeepening.CategoryInput {
        .init(name: name, points: points, readFailed: readFailed,
              formatValue: { "\(Int($0.rounded()))" })
    }

    /// 甲：近21天每天零点日汇总锚点一点（锚点按归日
    /// 所在段计入），此前21天前 15 天零点一点，另有
    /// 今天/未来/42 天窗外各一点；乙：近21天最后
    /// 9 天晚 20 时一点加同日晚间重复一点，此前21天
    /// 每天早 8 时一点；丙读取失败不进分母、其点
    /// 也不计数。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 11, day: 27, hour: 0,
                            count: 21)
        a += dailyPoints(year: 2026, month: 11, day: 6, hour: 0,
                         count: 15)
        a.append(point(year: 2026, month: 12, day: 18, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 12, day: 20, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 11, day: 5, hour: 8,
                       minute: 0, value: 60))
        var b = dailyPoints(year: 2026, month: 12, day: 9, hour: 20,
                            count: 9)
        b.append(point(year: 2026, month: 12, day: 9, hour: 21,
                       minute: 0, value: 60))
        b += dailyPoints(year: 2026, month: 11, day: 6, hour: 8,
                         count: 21)
        return [category(name: "静息心率", points: a, readFailed: false),
                category(name: "血氧", points: b, readFailed: false),
                category(name: "呼吸", points: dailyPoints(
                    year: 2026, month: 12, day: 9, hour: 8, count: 3),
                    readFailed: true)]
    }

    func testCompletenessRecent21Comparison() {
        let result = PanoramaDeepeningPhase18
            .completenessRecent21Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        // 类·天：近段甲 21 + 乙 9 = 30，此前段
        // 甲 15 + 乙 21 = 36；应有均为 2 类 × 21 天。
        XCTAssertEqual(result.segments.map(\.categoryDays), [30, 36])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [42, 42])
        XCTAssertEqual(result.segments.map(\.daysInWindow), [21, 21])
        // 30/42≈71%，36/42≈86%，相差未四舍五入
        // 14.285… 个百分点、渲染 14.3。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [71, 86])
        XCTAssertEqual(result.differencePoints ?? 0,
                       -14.285714285714286, accuracy: 0.000001)
        // 窗口内点：甲 21+15=36，乙 9+1+21=31，
        // 共 67；窗外今天/未来/42 天窗外各 1。
        XCTAssertEqual(result.windowPoints, 67)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["呼吸"])
        XCTAssertTrue(result.segments[0].line.contains(
            "近21天：完整度 71%（记录 30/42 类·天）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前21天：完整度 86%（记录 36/42 类·天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近21天比此前21天低，相差 14.3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("主睡眠只读近 186 天"))
        XCTAssertTrue(result.summaryLine.contains("42 天对照窗都在"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 21 天，占比仍可能被连续一周左右的记录左右"))
        // 覆盖：两段甲/乙合起来天天有记录，
        // 记录天数均 21 天。
        let coverage = PanoramaDeepeningPhase18
            .coverageRecent21Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [21, 21])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [100, 100])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 2])
        XCTAssertEqual(coverage.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(coverage.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
    }

    func testCoverageRecent21ComparisonPartial() {
        // 甲近段最后 9 天、此前段前 12 天；乙近段
        // 最后 6 天（与甲同日重叠）、此前段无记录。
        var a = dailyPoints(year: 2026, month: 12, day: 9, hour: 8,
                            count: 9)
        a += dailyPoints(year: 2026, month: 11, day: 6, hour: 8,
                         count: 12)
        let categories = [
            category(name: "静息心率", points: a, readFailed: false),
            category(name: "血氧", points: dailyPoints(
                year: 2026, month: 12, day: 12, hour: 20, count: 6),
                readFailed: false)]
        let coverage = PanoramaDeepeningPhase18
            .coverageRecent21Comparison(
                categories: categories, now: now, calendar: calendar)
        // 至少一类记录天数：近段 9 天（乙 6 天与甲
        // 重叠不重复算），此前段 12 天。
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [9, 12])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [43, 57])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 1])
        XCTAssertEqual(coverage.segments[1].uncoveredNames, ["血氧"])
        XCTAssertEqual(coverage.differencePoints ?? 0,
                       -14.285714285714286, accuracy: 0.000001)
        XCTAssertTrue(coverage.segments[0].line.contains(
            "近21天：至少一类记录 9/21 天（43%），覆盖 2/2 类"))
        XCTAssertTrue(coverage.segments[1].line.contains(
            "此前21天：至少一类记录 12/21 天（57%），覆盖 1/2 类"
                + "；血氧该段暂无记录（缺失不等于正常）"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "近21天比此前21天少，相差 14.3 个百分点"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "每段 21 天，占比仍可能被连续一周左右的记录左右"))
        // 完整度：近段类·天 9+6=15（36%），此前段
        // 12（29%），相差 7.1 个百分点。
        let completeness = PanoramaDeepeningPhase18
            .completenessRecent21Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [15, 12])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [36, 29])
        XCTAssertTrue(completeness.summaryLine.contains(
            "近21天比此前21天高，相差 7.1 个百分点"))
    }

    func testAnchoredOnlyOneSegmentAndEmptyAndAllFailed() {
        // 真实页面形状：只有零点日汇总锚点（12/12 起
        // 6 天至 12/17），全在近段；此前段无记录，
        // 明说不能对照、百分比 nil 不填零。
        let anchored = [category(name: "静息心率", points: dailyPoints(
            year: 2026, month: 12, day: 12, hour: 0, count: 6),
            readFailed: false)]
        let completeness = PanoramaDeepeningPhase18
            .completenessRecent21Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [6, 0])
        // 近段 6/21≈29%，此前段 nil。
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [29, nil])
        XCTAssertNil(completeness.differencePoints)
        XCTAssertEqual(completeness.windowPoints, 6)
        XCTAssertTrue(completeness.segments[1].line.contains(
            "此前21天：这 21 个完整日里暂无记录，"
                + "暂不能判断完整度（不填零，不等于没有记录）"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "此前21天暂无记录，两段不能对照"))
        let coverage = PanoramaDeepeningPhase18
            .coverageRecent21Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [6, 0])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [29, nil])
        XCTAssertNil(coverage.differencePoints)
        XCTAssertTrue(coverage.summaryLine.contains(
            "此前21天暂无记录，两段不能对照"))
        // 空态：两段百分比 nil、明说暂不能判断，不报 0%。
        let empty = PanoramaDeepeningPhase18
            .completenessRecent21Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertNil(empty.differencePoints)
        XCTAssertTrue(empty.summaryLine.contains("近 42 个完整日里"))
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断"))
        XCTAssertTrue(empty.summaryLine.contains("不等于没有记录"))
        let emptyCoverage = PanoramaDeepeningPhase18
            .coverageRecent21Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(emptyCoverage.segments.map(\.recordedPercent),
                       [nil, nil])
        // 全读取失败：不进分母、暂不能判断。
        let failed = PanoramaDeepeningPhase18
            .completenessRecent21Comparison(
                categories: [category(name: "静息心率", points: dailyPoints(
                    year: 2026, month: 12, day: 9, hour: 8, count: 3),
                    readFailed: true)],
                now: now, calendar: calendar)
        XCTAssertEqual(failed.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertEqual(failed.windowPoints, 0)
        XCTAssertEqual(failed.readFailedCategoryNames, ["静息心率"])
        XCTAssertTrue(failed.summaryLine.contains("读取失败"))
    }

    func testWindowAndSegmentBoundaries() {
        // 2026/11/6 为此前段首日、11/5 窗外，
        // 11/26 23:59 此前段末日，11/27 零点近段
        // 首日，12/17 23:59 近段末日，12/18 今天与
        // 未来排除，NaN 剔除不计数。
        let categories = [category(name: "静息心率", points: [
            point(year: 2026, month: 11, day: 6, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 11, day: 5, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 11, day: 26, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 11, day: 27, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 17, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 12, day: 18, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 25, hour: 8,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 16, hour: 8,
                  minute: 0, value: .nan)], readFailed: false)]
        let result = PanoramaDeepeningPhase18
            .completenessRecent21Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [2, 2])
        XCTAssertEqual(result.windowPoints, 4)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        // 两段均 2/21≈10%，相差 0.0 个百分点。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [10, 10])
        XCTAssertEqual(result.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(result.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
        let coverage = PanoramaDeepeningPhase18
            .coverageRecent21Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [10, 10])
    }
}
