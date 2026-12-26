import XCTest
@testable import HealthCore

final class PanoramaDeepeningPhase22Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）；
    /// 近49天为 2026 年 10 月 30 日至 12 月 17 日，
    /// 此前49天为 2026 年 9 月 11 日至 10 月 29 日，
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

    /// 甲：近49天每天零点日汇总锚点一点（锚点按归日
    /// 所在段计入），此前49天前 35 天零点一点，另有
    /// 今天/未来/98 天窗外各一点；乙：近49天最后
    /// 21 天晚 20 时一点加同日晚间重复一点，此前49天
    /// 每天早 8 时一点；丙读取失败不进分母、其点
    /// 也不计数。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 10, day: 30, hour: 0,
                            count: 49)
        a += dailyPoints(year: 2026, month: 9, day: 11, hour: 0,
                         count: 35)
        a.append(point(year: 2026, month: 12, day: 18, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 12, day: 20, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 9, day: 10, hour: 8,
                       minute: 0, value: 60))
        var b = dailyPoints(year: 2026, month: 11, day: 27, hour: 20,
                            count: 21)
        b.append(point(year: 2026, month: 11, day: 27, hour: 21,
                       minute: 0, value: 60))
        b += dailyPoints(year: 2026, month: 9, day: 11, hour: 8,
                         count: 49)
        return [category(name: "静息心率", points: a, readFailed: false),
                category(name: "血氧", points: b, readFailed: false),
                category(name: "呼吸", points: dailyPoints(
                    year: 2026, month: 12, day: 9, hour: 8, count: 3),
                    readFailed: true)]
    }

    func testCompletenessRecent49Comparison() {
        let result = PanoramaDeepeningPhase22
            .completenessRecent49Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        // 类·天：近段甲 49 + 乙 21 = 70，此前段
        // 甲 35 + 乙 49 = 84；应有均为 2 类 × 49 天。
        XCTAssertEqual(result.segments.map(\.categoryDays), [70, 84])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [98, 98])
        XCTAssertEqual(result.segments.map(\.daysInWindow), [49, 49])
        // 70/98≈71%，84/98≈86%，相差未四舍五入
        // 14.285… 个百分点、渲染 14.3。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [71, 86])
        XCTAssertEqual(result.differencePoints ?? 0,
                       -14.285714285714286, accuracy: 0.000001)
        // 窗口内点：甲 49+35=84，乙 21+1+49=71，
        // 共 155；窗外今天/未来/98 天窗外各 1。
        XCTAssertEqual(result.windowPoints, 155)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["呼吸"])
        XCTAssertTrue(result.segments[0].line.contains(
            "近49天：完整度 71%（记录 70/98 类·天）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前49天：完整度 86%（记录 84/98 类·天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近49天比此前49天低，相差 14.3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("主睡眠只读近 186 天"))
        XCTAssertTrue(result.summaryLine.contains("98 天对照窗都在"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 49 天，占比仍可能被连续四周左右的记录左右"))
        // 覆盖：两段甲/乙合起来天天有记录，
        // 记录天数均 49 天。
        let coverage = PanoramaDeepeningPhase22
            .coverageRecent49Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [49, 49])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [100, 100])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 2])
        XCTAssertEqual(coverage.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(coverage.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "每段 49 天，占比仍可能被连续四五周的记录左右"))
    }

    func testCoverageRecent49ComparisonPartial() {
        // 甲近段最后 14 天、此前段前 20 天；乙近段
        // 最后 10 天（与甲同日重叠）、此前段无记录。
        var a = dailyPoints(year: 2026, month: 12, day: 4, hour: 8,
                            count: 14)
        a += dailyPoints(year: 2026, month: 9, day: 11, hour: 8,
                         count: 20)
        let categories = [
            category(name: "静息心率", points: a, readFailed: false),
            category(name: "血氧", points: dailyPoints(
                year: 2026, month: 12, day: 8, hour: 20, count: 10),
                readFailed: false)]
        let coverage = PanoramaDeepeningPhase22
            .coverageRecent49Comparison(
                categories: categories, now: now, calendar: calendar)
        // 至少一类记录天数：近段 14 天（乙 10 天与甲
        // 重叠不重复算），此前段 20 天。
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [14, 20])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [29, 41])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 1])
        XCTAssertEqual(coverage.segments[1].uncoveredNames, ["血氧"])
        XCTAssertEqual(coverage.differencePoints ?? 0,
                       -12.244897959183673, accuracy: 0.000001)
        XCTAssertTrue(coverage.segments[0].line.contains(
            "近49天：至少一类记录 14/49 天（29%），覆盖 2/2 类"))
        XCTAssertTrue(coverage.segments[1].line.contains(
            "此前49天：至少一类记录 20/49 天（41%），覆盖 1/2 类"
                + "；血氧该段暂无记录（缺失不等于正常）"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "近49天比此前49天少，相差 12.2 个百分点"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "每段 49 天，占比仍可能被连续四五周的记录左右"))
        // 完整度：近段类·天 14+10=24（24%），此前段
        // 20（20%），相差 4.1 个百分点。
        let completeness = PanoramaDeepeningPhase22
            .completenessRecent49Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [24, 20])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [24, 20])
        XCTAssertTrue(completeness.summaryLine.contains(
            "近49天比此前49天高，相差 4.1 个百分点"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "每段 49 天，占比仍可能被连续四周左右的记录左右"))
    }

    func testAnchoredOnlyOneSegmentAndEmptyAndAllFailed() {
        // 真实页面形状：只有零点日汇总锚点（12/12 起
        // 6 天至 12/17），全在近段；此前段无记录，
        // 明说不能对照、百分比 nil 不填零。
        let anchored = [category(name: "静息心率", points: dailyPoints(
            year: 2026, month: 12, day: 12, hour: 0, count: 6),
            readFailed: false)]
        let completeness = PanoramaDeepeningPhase22
            .completenessRecent49Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [6, 0])
        // 近段 6/49≈12%，此前段 nil。
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [12, nil])
        XCTAssertNil(completeness.differencePoints)
        XCTAssertEqual(completeness.windowPoints, 6)
        XCTAssertTrue(completeness.segments[1].line.contains(
            "此前49天：这 49 个完整日里暂无记录，"
                + "暂不能判断完整度（不填零，不等于没有记录）"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "此前49天暂无记录，两段不能对照"))
        let coverage = PanoramaDeepeningPhase22
            .coverageRecent49Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [6, 0])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [12, nil])
        XCTAssertNil(coverage.differencePoints)
        XCTAssertTrue(coverage.summaryLine.contains(
            "此前49天暂无记录，两段不能对照"))
        // 空态：两段百分比 nil、明说暂不能判断，不报 0%。
        let empty = PanoramaDeepeningPhase22
            .completenessRecent49Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertNil(empty.differencePoints)
        XCTAssertTrue(empty.summaryLine.contains("近 98 个完整日里"))
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断"))
        XCTAssertTrue(empty.summaryLine.contains("不等于没有记录"))
        let emptyCoverage = PanoramaDeepeningPhase22
            .coverageRecent49Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(emptyCoverage.segments.map(\.recordedPercent),
                       [nil, nil])
        XCTAssertTrue(emptyCoverage.summaryLine.contains(
            "近 98 个完整日里"))
        // 全读取失败：不进分母、暂不能判断。
        let failed = PanoramaDeepeningPhase22
            .completenessRecent49Comparison(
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
        // 2026/9/11 为此前段首日、9/10 窗外，
        // 10/29 23:59 此前段末日，10/30 零点近段
        // 首日，12/17 23:59 近段末日，12/18 今天与
        // 未来排除，NaN 剔除不计数。
        let categories = [category(name: "静息心率", points: [
            point(year: 2026, month: 9, day: 11, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 9, day: 10, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 10, day: 29, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 10, day: 30, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 17, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 12, day: 18, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 25, hour: 8,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 16, hour: 8,
                  minute: 0, value: .nan)], readFailed: false)]
        let result = PanoramaDeepeningPhase22
            .completenessRecent49Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [2, 2])
        XCTAssertEqual(result.windowPoints, 4)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        // 两段均 2/49≈4%，相差 0.0 个百分点。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [4, 4])
        XCTAssertEqual(result.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(result.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
        let coverage = PanoramaDeepeningPhase22
            .coverageRecent49Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [4, 4])
    }
}
