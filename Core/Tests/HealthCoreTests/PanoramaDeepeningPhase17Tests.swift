import XCTest
@testable import HealthCore

final class PanoramaDeepeningPhase17Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）；
    /// 近14天为 2026 年 12 月 4 日至 12 月 17 日，
    /// 此前14天为 2026 年 11 月 20 日至 12 月 3 日，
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

    /// 甲：近14天每天零点日汇总锚点一点（锚点按归日
    /// 所在段计入），此前14天前 10 天零点一点，另有
    /// 今天/未来/28 天窗外各一点；乙：近14天最后
    /// 6 天晚 20 时一点加同日晚间重复一点，此前14天
    /// 每天早 8 时一点；丙读取失败不进分母、其点
    /// 也不计数。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 12, day: 4, hour: 0,
                            count: 14)
        a += dailyPoints(year: 2026, month: 11, day: 20, hour: 0,
                         count: 10)
        a.append(point(year: 2026, month: 12, day: 18, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 12, day: 20, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 11, day: 19, hour: 8,
                       minute: 0, value: 60))
        var b = dailyPoints(year: 2026, month: 12, day: 12, hour: 20,
                            count: 6)
        b.append(point(year: 2026, month: 12, day: 12, hour: 21,
                       minute: 0, value: 60))
        b += dailyPoints(year: 2026, month: 11, day: 20, hour: 8,
                         count: 14)
        return [category(name: "静息心率", points: a, readFailed: false),
                category(name: "血氧", points: b, readFailed: false),
                category(name: "呼吸", points: dailyPoints(
                    year: 2026, month: 12, day: 12, hour: 8, count: 3),
                    readFailed: true)]
    }

    func testCompletenessRecent14Comparison() {
        let result = PanoramaDeepeningPhase17
            .completenessRecent14Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        // 类·天：近段甲 14 + 乙 6 = 20，此前段
        // 甲 10 + 乙 14 = 24；应有均为 2 类 × 14 天。
        XCTAssertEqual(result.segments.map(\.categoryDays), [20, 24])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [28, 28])
        XCTAssertEqual(result.segments.map(\.daysInWindow), [14, 14])
        // 20/28≈71%，24/28≈86%，相差未四舍五入
        // 14.285… 个百分点、渲染 14.3。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [71, 86])
        XCTAssertEqual(result.differencePoints ?? 0,
                       -14.285714285714286, accuracy: 0.000001)
        // 窗口内点：甲 14+10=24，乙 6+1+14=21，
        // 共 45；窗外今天/未来/28 天窗外各 1。
        XCTAssertEqual(result.windowPoints, 45)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["呼吸"])
        XCTAssertTrue(result.segments[0].line.contains(
            "近14天：完整度 71%（记录 20/28 类·天）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前14天：完整度 86%（记录 24/28 类·天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近14天比此前14天低，相差 14.3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("主睡眠只读近 186 天"))
        XCTAssertTrue(result.summaryLine.contains("28 天对照窗都在"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 14 天，占比仍可能被连续几天的记录左右"))
        // 覆盖：两段甲/乙合起来天天有记录，
        // 记录天数均 14 天。
        let coverage = PanoramaDeepeningPhase17
            .coverageRecent14Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [14, 14])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [100, 100])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 2])
        XCTAssertEqual(coverage.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(coverage.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
    }

    func testCoverageRecent14ComparisonPartial() {
        // 甲近段最后 6 天、此前段前 8 天；乙近段
        // 最后 4 天（与甲同日重叠）、此前段无记录。
        var a = dailyPoints(year: 2026, month: 12, day: 12, hour: 8,
                            count: 6)
        a += dailyPoints(year: 2026, month: 11, day: 20, hour: 8,
                         count: 8)
        let categories = [
            category(name: "静息心率", points: a, readFailed: false),
            category(name: "血氧", points: dailyPoints(
                year: 2026, month: 12, day: 14, hour: 20, count: 4),
                readFailed: false)]
        let coverage = PanoramaDeepeningPhase17
            .coverageRecent14Comparison(
                categories: categories, now: now, calendar: calendar)
        // 至少一类记录天数：近段 6 天（乙 4 天与甲
        // 重叠不重复算），此前段 8 天。
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [6, 8])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [43, 57])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 1])
        XCTAssertEqual(coverage.segments[1].uncoveredNames, ["血氧"])
        XCTAssertEqual(coverage.differencePoints ?? 0,
                       -14.285714285714286, accuracy: 0.000001)
        XCTAssertTrue(coverage.segments[0].line.contains(
            "近14天：至少一类记录 6/14 天（43%），覆盖 2/2 类"))
        XCTAssertTrue(coverage.segments[1].line.contains(
            "此前14天：至少一类记录 8/14 天（57%），覆盖 1/2 类"
                + "；血氧该段暂无记录（缺失不等于正常）"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "近14天比此前14天少，相差 14.3 个百分点"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "每段 14 天，占比仍可能被连续几天的记录左右"))
        // 完整度：近段类·天 6+4=10（36%），此前段
        // 8（29%），相差 7.1 个百分点。
        let completeness = PanoramaDeepeningPhase17
            .completenessRecent14Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [10, 8])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [36, 29])
        XCTAssertTrue(completeness.summaryLine.contains(
            "近14天比此前14天高，相差 7.1 个百分点"))
    }

    func testAnchoredOnlyOneSegmentAndEmptyAndAllFailed() {
        // 真实页面形状：只有零点日汇总锚点（12/14 起
        // 4 天至 12/17），全在近段；此前段无记录，
        // 明说不能对照、百分比 nil 不填零。
        let anchored = [category(name: "静息心率", points: dailyPoints(
            year: 2026, month: 12, day: 14, hour: 0, count: 4),
            readFailed: false)]
        let completeness = PanoramaDeepeningPhase17
            .completenessRecent14Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [4, 0])
        // 近段 4/14≈29%，此前段 nil。
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [29, nil])
        XCTAssertNil(completeness.differencePoints)
        XCTAssertEqual(completeness.windowPoints, 4)
        XCTAssertTrue(completeness.segments[1].line.contains(
            "此前14天：这 14 个完整日里暂无记录，"
                + "暂不能判断完整度（不填零，不等于没有记录）"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "此前14天暂无记录，两段不能对照"))
        let coverage = PanoramaDeepeningPhase17
            .coverageRecent14Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [4, 0])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [29, nil])
        XCTAssertNil(coverage.differencePoints)
        XCTAssertTrue(coverage.summaryLine.contains(
            "此前14天暂无记录，两段不能对照"))
        // 空态：两段百分比 nil、明说暂不能判断，不报 0%。
        let empty = PanoramaDeepeningPhase17
            .completenessRecent14Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertNil(empty.differencePoints)
        XCTAssertTrue(empty.summaryLine.contains("近 28 个完整日里"))
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断"))
        XCTAssertTrue(empty.summaryLine.contains("不等于没有记录"))
        let emptyCoverage = PanoramaDeepeningPhase17
            .coverageRecent14Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(emptyCoverage.segments.map(\.recordedPercent),
                       [nil, nil])
        // 全读取失败：不进分母、暂不能判断。
        let failed = PanoramaDeepeningPhase17
            .completenessRecent14Comparison(
                categories: [category(name: "静息心率", points: dailyPoints(
                    year: 2026, month: 12, day: 12, hour: 8, count: 3),
                    readFailed: true)],
                now: now, calendar: calendar)
        XCTAssertEqual(failed.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertEqual(failed.windowPoints, 0)
        XCTAssertEqual(failed.readFailedCategoryNames, ["静息心率"])
        XCTAssertTrue(failed.summaryLine.contains("读取失败"))
    }

    func testWindowAndSegmentBoundaries() {
        // 2026/11/20 为此前段首日、11/19 窗外，
        // 12/3 23:59 此前段末日，12/4 零点近段
        // 首日，12/17 23:59 近段末日，12/18 今天与
        // 未来排除，NaN 剔除不计数。
        let categories = [category(name: "静息心率", points: [
            point(year: 2026, month: 11, day: 20, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 11, day: 19, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 12, day: 3, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 12, day: 4, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 17, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 12, day: 18, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 25, hour: 8,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 16, hour: 8,
                  minute: 0, value: .nan)], readFailed: false)]
        let result = PanoramaDeepeningPhase17
            .completenessRecent14Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [2, 2])
        XCTAssertEqual(result.windowPoints, 4)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        // 两段均 2/14≈14%，相差 0.0 个百分点。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [14, 14])
        XCTAssertEqual(result.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(result.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
        let coverage = PanoramaDeepeningPhase17
            .coverageRecent14Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [14, 14])
    }
}
