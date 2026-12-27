import XCTest
@testable import HealthCore

final class PanoramaDeepeningPhase31Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）；
    /// 近112天为 2026 年 8 月 28 日至 12 月 17 日，
    /// 此前112天为 2026 年 5 月 8 日至 8 月 27 日，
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

    /// 甲：近112天每天零点日汇总锚点一点（锚点按归日
    /// 所在段计入），此前112天前 80 天零点一点，另有
    /// 今天/未来/224 天窗外各一点；乙：近112天最后
    /// 51 天晚 20 时一点加同日晚间重复一点，此前112天
    /// 每天早 8 时一点；丙读取失败不进分母、其点
    /// 也不计数。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 8, day: 28, hour: 0,
                            count: 112)
        a += dailyPoints(year: 2026, month: 5, day: 8, hour: 0,
                         count: 80)
        a.append(point(year: 2026, month: 12, day: 18, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 12, day: 20, hour: 8,
                       minute: 0, value: 60))
        a.append(point(year: 2026, month: 5, day: 7, hour: 8,
                       minute: 0, value: 60))
        var b = dailyPoints(year: 2026, month: 10, day: 28, hour: 20,
                            count: 51)
        b.append(point(year: 2026, month: 10, day: 28, hour: 21,
                       minute: 0, value: 60))
        b += dailyPoints(year: 2026, month: 5, day: 8, hour: 8,
                         count: 112)
        return [category(name: "静息心率", points: a, readFailed: false),
                category(name: "血氧", points: b, readFailed: false),
                category(name: "呼吸", points: dailyPoints(
                    year: 2026, month: 12, day: 9, hour: 8, count: 3),
                    readFailed: true)]
    }

    func testCompletenessRecent112Comparison() {
        let result = PanoramaDeepeningPhase31
            .completenessRecent112Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        // 类·天：近段甲 112 + 乙 51 = 163，此前段
        // 甲 80 + 乙 112 = 192；应有均为 2 类 × 112 天。
        XCTAssertEqual(result.segments.map(\.categoryDays), [163, 192])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [224, 224])
        XCTAssertEqual(result.segments.map(\.daysInWindow), [112, 112])
        // 163/224≈73%，192/224≈86%，相差未四舍五入
        // 12.946… 个百分点、渲染 12.9。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [73, 86])
        XCTAssertEqual(result.differencePoints ?? 0,
                       -12.946428571428571, accuracy: 0.000001)
        // 窗口内点：甲 112+80=192，乙 51+1+112=164，
        // 共 356；窗外今天/未来/224 天窗外各 1。
        XCTAssertEqual(result.windowPoints, 356)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["呼吸"])
        XCTAssertTrue(result.segments[0].line.contains(
            "近112天：完整度 73%（记录 163/224 类·天）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前112天：完整度 86%（记录 192/224 类·天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近112天比此前112天低，相差 12.9 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("主睡眠只读近 186 天"))
        XCTAssertTrue(result.summaryLine.contains("此前段最前面 38 天的"))
        XCTAssertTrue(result.summaryLine.contains("此前段完整度可能低估"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 112 天，占比仍可能被连续十三周左右的记录左右"))
        // 覆盖：两段甲/乙合起来天天有记录，
        // 记录天数均 112 天。
        let coverage = PanoramaDeepeningPhase31
            .coverageRecent112Comparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [112, 112])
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
            "每段 112 天，占比仍可能被连续十三十四周的记录左右"))
    }

    func testCoverageRecent112ComparisonPartial() {
        // 甲近段最后 30 天、此前段前 45 天；乙近段
        // 最后 18 天（与甲同日重叠）、此前段无记录。
        var a = dailyPoints(year: 2026, month: 11, day: 18, hour: 8,
                            count: 30)
        a += dailyPoints(year: 2026, month: 5, day: 8, hour: 8,
                         count: 45)
        let categories = [
            category(name: "静息心率", points: a, readFailed: false),
            category(name: "血氧", points: dailyPoints(
                year: 2026, month: 11, day: 30, hour: 20, count: 18),
                readFailed: false)]
        let coverage = PanoramaDeepeningPhase31
            .coverageRecent112Comparison(
                categories: categories, now: now, calendar: calendar)
        // 至少一类记录天数：近段 30 天（乙 18 天与甲
        // 重叠不重复算），此前段 45 天。
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [30, 45])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [27, 40])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 1])
        XCTAssertEqual(coverage.segments[1].uncoveredNames, ["血氧"])
        XCTAssertEqual(coverage.differencePoints ?? 0,
                       -13.392857142857142, accuracy: 0.000001)
        XCTAssertTrue(coverage.segments[0].line.contains(
            "近112天：至少一类记录 30/112 天（27%），覆盖 2/2 类"))
        XCTAssertTrue(coverage.segments[1].line.contains(
            "此前112天：至少一类记录 45/112 天（40%），覆盖 1/2 类"
                + "；血氧该段暂无记录（缺失不等于正常）"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "近112天比此前112天少，相差 13.4 个百分点"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "每段 112 天，占比仍可能被连续十三十四周的记录左右"))
        // 完整度：近段类·天 30+18=48（21%），此前段
        // 45（20%），相差未四舍五入 1.339… 个百分点、
        // 渲染 1.3。
        let completeness = PanoramaDeepeningPhase31
            .completenessRecent112Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [48, 45])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [21, 20])
        XCTAssertTrue(completeness.summaryLine.contains(
            "近112天比此前112天高，相差 1.3 个百分点"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "每段 112 天，占比仍可能被连续十三周左右的记录左右"))
    }

    func testAnchoredOnlyOneSegmentAndEmptyAndAllFailed() {
        // 真实页面形状：只有零点日汇总锚点（12/12 起
        // 6 天至 12/17），全在近段；此前段无记录，
        // 明说不能对照、百分比 nil 不填零。
        let anchored = [category(name: "静息心率", points: dailyPoints(
            year: 2026, month: 12, day: 12, hour: 0, count: 6),
            readFailed: false)]
        let completeness = PanoramaDeepeningPhase31
            .completenessRecent112Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [6, 0])
        // 近段 6/112≈5%（1 类 × 112 天），此前段 nil。
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [5, nil])
        XCTAssertNil(completeness.differencePoints)
        XCTAssertEqual(completeness.windowPoints, 6)
        XCTAssertTrue(completeness.segments[1].line.contains(
            "此前112天：这 112 个完整日里暂无记录，"
                + "暂不能判断完整度（不填零，不等于没有记录）"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "此前112天暂无记录，两段不能对照"))
        let coverage = PanoramaDeepeningPhase31
            .coverageRecent112Comparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [6, 0])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [5, nil])
        XCTAssertNil(coverage.differencePoints)
        XCTAssertTrue(coverage.summaryLine.contains(
            "此前112天暂无记录，两段不能对照"))
        // 空态：两段百分比 nil、明说暂不能判断，不报 0%。
        let empty = PanoramaDeepeningPhase31
            .completenessRecent112Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertNil(empty.differencePoints)
        XCTAssertTrue(empty.summaryLine.contains("近 224 个完整日里"))
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断"))
        XCTAssertTrue(empty.summaryLine.contains("不等于没有记录"))
        let emptyCoverage = PanoramaDeepeningPhase31
            .coverageRecent112Comparison(
                categories: [category(name: "静息心率", points: [],
                                      readFailed: false)],
                now: now, calendar: calendar)
        XCTAssertEqual(emptyCoverage.segments.map(\.recordedPercent),
                       [nil, nil])
        XCTAssertTrue(emptyCoverage.summaryLine.contains(
            "近 224 个完整日里"))
        // 全读取失败：不进分母、暂不能判断。
        let failed = PanoramaDeepeningPhase31
            .completenessRecent112Comparison(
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
        // 2026/5/8 为此前段首日、5/7 窗外，
        // 8/27 23:59 此前段末日，8/28 零点近段
        // 首日，12/17 23:59 近段末日，12/18 今天与
        // 未来排除，NaN 剔除不计数。
        let categories = [category(name: "静息心率", points: [
            point(year: 2026, month: 5, day: 8, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 5, day: 7, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 8, day: 27, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 8, day: 28, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 17, hour: 23,
                  minute: 59, value: 60),
            point(year: 2026, month: 12, day: 18, hour: 0,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 25, hour: 8,
                  minute: 0, value: 60),
            point(year: 2026, month: 12, day: 16, hour: 8,
                  minute: 0, value: .nan)], readFailed: false)]
        let result = PanoramaDeepeningPhase31
            .completenessRecent112Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [2, 2])
        XCTAssertEqual(result.windowPoints, 4)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        // 两段均 2/112≈2%，相差 0.0 个百分点。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [2, 2])
        XCTAssertEqual(result.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(result.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
        let coverage = PanoramaDeepeningPhase31
            .coverageRecent112Comparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [2, 2])
    }
}
