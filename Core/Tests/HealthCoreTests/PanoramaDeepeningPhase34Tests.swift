import XCTest
@testable import HealthCore

final class PanoramaDeepeningPhase34Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）；
    /// 近133天为 2026 年 8 月 7 日至 12 月 17 日，
    /// 此前133天为 2026 年 3 月 27 日至 8 月 6 日，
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

    /// 甲：近133天每天零点日汇总锚点一点（锚点按归日
    /// 所在段计入），此前133天前 84 天零点一点，另有
    /// 今天/未来/266 天窗外各一点；乙：近133天最后
    /// 54 天晚 20 时一点加同日晚间重复一点，此前133天
    /// 每天早 8 时一点；丙读取失败不进分母、其点
    /// 也不计数。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 8, day: 7, hour: 0,
                            count: 133)
        a += dailyPoints(year: 2026, month: 3, day: 27, hour: 0,
                         count: 84)
        a.append(point(year: 2026, month: 12, day: 18, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 12, day: 20, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 3, day: 26, hour: 8,
                       minute: 0, value: 60))
        var b = dailyPoints(year: 2026, month: 10, day: 25, hour: 20,
                            count: 54)
        b.append(point(year: 2026, month: 10, day: 25, hour: 21,
                       minute: 0, value: 60))
        b += dailyPoints(year: 2026, month: 3, day: 27, hour: 8,
                         count: 133)
        return [category(name: "静息心率", points: a, readFailed: false),
                category(name: "血氧", points: b, readFailed: false),
                category(name: "呼吸", points: dailyPoints(
                    year: 2026, month: 12, day: 9, hour: 8, count: 3),
                    readFailed: true)]
    }

    func testCompletenessRecent133Comparison() {
        let result = PanoramaDeepeningPhase34
            .completenessRecent133Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        // 类·天：近段甲 133 + 乙 54 = 187，此前段
        // 甲 84 + 乙 133 = 217；应有均为 2 类 × 133 天。
        XCTAssertEqual(result.segments.map(\.categoryDays), [187, 217])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [266, 266])
        XCTAssertEqual(result.segments.map(\.daysInWindow), [133, 133])
        // 187/266≈70%，217/266≈82%，相差未四舍五入
        // 11.278… 个百分点、渲染 11.3。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [70, 82])
        XCTAssertEqual(result.differencePoints ?? 0,
                       -11.278195488721805, accuracy: 0.000001)
        // 窗口内点：甲 133+84=217，乙 54+1+133=188，
        // 共 405；窗外今天/未来/266 天窗外各 1。
        XCTAssertEqual(result.windowPoints, 405)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["呼吸"])
        XCTAssertTrue(result.segments[0].line.contains(
            "近133天：完整度 70%（记录 187/266 类·天）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前133天：完整度 82%（记录 217/266 类·天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近133天比此前133天低，相差 11.3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("主睡眠只读近 186 天"))
        XCTAssertTrue(result.summaryLine.contains("此前段最前面 80 天的"))
        XCTAssertTrue(result.summaryLine.contains("此前段完整度可能低估"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 133 天，占比仍可能被连续十六周左右的记录左右"))
        // 覆盖：两段甲/乙合起来天天有记录，
        // 记录天数均 133 天。
        let coverage = PanoramaDeepeningPhase34
            .coverageRecent133Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [133, 133])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [100, 100])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 2])
        XCTAssertEqual(coverage.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(coverage.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
        XCTAssertTrue(coverage.summaryLine.contains("此前段覆盖可能低估"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "每段 133 天，占比仍可能被连续十六十七周的记录左右"))
    }

    func testCoverageRecent133ComparisonPartial() {
        // 甲近段最后 30 天、此前段前 45 天；乙近段
        // 最后 18 天（与甲同日重叠）、此前段无记录。
        var a = dailyPoints(year: 2026, month: 11, day: 18, hour: 8,
                            count: 30)
        a += dailyPoints(year: 2026, month: 3, day: 27, hour: 8,
                         count: 45)
        let categories = [
            category(name: "静息心率", points: a, readFailed: false),
            category(name: "血氧", points: dailyPoints(
                year: 2026, month: 11, day: 30, hour: 20, count: 18),
                readFailed: false)]
        let coverage = PanoramaDeepeningPhase34
            .coverageRecent133Comparison(
                categories: categories, now: now, calendar: calendar)
        // 至少一类记录天数：近段 30 天（乙 18 天与甲
        // 重叠不重复算），此前段 45 天。
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [30, 45])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [23, 34])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 1])
        XCTAssertEqual(coverage.segments[1].uncoveredNames, ["血氧"])
        XCTAssertEqual(coverage.differencePoints ?? 0,
                       -11.278195488721805, accuracy: 0.000001)
        XCTAssertTrue(coverage.segments[0].line.contains(
            "近133天：至少一类记录 30/133 天（23%），覆盖 2/2 类"))
        XCTAssertTrue(coverage.segments[1].line.contains(
            "此前133天：至少一类记录 45/133 天（34%），覆盖 1/2 类"
                + "；血氧该段暂无记录（缺失不等于正常）"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "近133天比此前133天少，相差 11.3 个百分点"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "每段 133 天，占比仍可能被连续十六十七周的记录左右"))
        // 完整度：近段类·天 30+18=48（18%），此前段
        // 45（17%），相差未四舍五入 1.128… 个百分点、
        // 渲染 1.1。
        let completeness = PanoramaDeepeningPhase34
            .completenessRecent133Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [48, 45])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [18, 17])
        XCTAssertTrue(completeness.summaryLine.contains(
            "近133天比此前133天高，相差 1.1 个百分点"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "每段 133 天，占比仍可能被连续十六周左右的记录左右"))
    }

    func testAnchoredOnlyOneSegmentAndEmptyAndAllFailed() {
        // 真实页面形状：只有零点日汇总锚点（12/12 起
        // 6 天至 12/17），全在近段；此前段无记录，
        // 明说不能对照、百分比 nil 不填零。
        let anchored = [category(name: "静息心率", points: dailyPoints(
            year: 2026, month: 12, day: 12, hour: 0, count: 6),
            readFailed: false)]
        let completeness = PanoramaDeepeningPhase34
            .completenessRecent133Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [6, 0])
        // 近段 6/133≈5%（1 类 × 133 天），此前段 nil。
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [5, nil])
        XCTAssertNil(completeness.differencePoints)
        XCTAssertEqual(completeness.windowPoints, 6)
        XCTAssertTrue(completeness.segments[1].line.contains(
            "此前133天：这 133 个完整日里暂无记录，"
                + "暂不能判断完整度（不填零，不等于没有记录）"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "此前133天暂无记录，两段不能对照"))
        let coverage = PanoramaDeepeningPhase34
            .coverageRecent133Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [6, 0])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [5, nil])
        XCTAssertNil(coverage.differencePoints)
        XCTAssertTrue(coverage.summaryLine.contains(
            "此前133天暂无记录，两段不能对照"))
        // 空态：两段百分比 nil、明说暂不能判断，不报 0%。
        let empty = PanoramaDeepeningPhase34
            .completenessRecent133Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertNil(empty.differencePoints)
        XCTAssertTrue(empty.summaryLine.contains("近 266 个完整日里"))
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断"))
        XCTAssertTrue(empty.summaryLine.contains("不等于没有记录"))
        let emptyCoverage = PanoramaDeepeningPhase34
            .coverageRecent133Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(emptyCoverage.segments.map(\.recordedPercent),
                       [nil, nil])
        XCTAssertTrue(emptyCoverage.summaryLine.contains(
            "近 266 个完整日里"))
        // 全读取失败：不进分母、暂不能判断。
        let failed = PanoramaDeepeningPhase34
            .completenessRecent133Comparison(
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
        // 2026/3/27 为此前段首日、3/26 窗外，
        // 8/6 23:59 此前段末日，8/7 零点近段
        // 首日，12/17 23:59 近段末日，12/18 今天与
        // 未来排除，NaN 剔除不计数。
        let categories = [category(name: "静息心率", points: [
            point(year: 2026, month: 3, day: 27, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 3, day: 26, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 8, day: 6, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 8, day: 7, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 17, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 12, day: 18, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 25, hour: 8,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 16, hour: 8,
                  minute: 0, value: .nan)], readFailed: false)]
        let result = PanoramaDeepeningPhase34
            .completenessRecent133Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [2, 2])
        XCTAssertEqual(result.windowPoints, 4)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        // 两段均 2/133≈2%，相差 0.0 个百分点。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [2, 2])
        XCTAssertEqual(result.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(result.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
        let coverage = PanoramaDeepeningPhase34
            .coverageRecent133Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [2, 2])
    }
}
