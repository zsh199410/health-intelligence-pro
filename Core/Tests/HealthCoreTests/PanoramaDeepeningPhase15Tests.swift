import XCTest
@testable import HealthCore

final class PanoramaDeepeningPhase15Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海）；
    /// 近30天为 2026 年 11 月 18 日至 12 月 17 日，
    /// 此前30天为 2026 年 10 月 19 日至 11 月 17 日，
    /// 今天不进窗口。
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

    /// 甲：近30天每天零点日汇总锚点一点（锚点按归日
    /// 所在段计入），此前30天前 15 天零点一点，另有
    /// 今天/未来/60 天窗外各一点；乙：近30天最后
    /// 10 天晚 20 时一点加同日晚间重复一点，此前30天
    /// 每天早 8 时一点；丙读取失败不进分母、其点
    /// 也不计数。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 11, day: 18, hour: 0,
                            count: 30)
        a += dailyPoints(year: 2026, month: 10, day: 19, hour: 0,
                         count: 15)
        a.append(point(year: 2026, month: 12, day: 18, hour: 8))
        a.append(point(year: 2026, month: 12, day: 20, hour: 8))
        a.append(point(year: 2026, month: 10, day: 18, hour: 8))
        var b = dailyPoints(year: 2026, month: 12, day: 8, hour: 20,
                            count: 10)
        b.append(point(year: 2026, month: 12, day: 8, hour: 21))
        b += dailyPoints(year: 2026, month: 10, day: 19, hour: 8,
                         count: 30)
        return [category("静息心率", points: a),
                category("血氧", points: b),
                category("呼吸", points: dailyPoints(
                    year: 2026, month: 12, day: 1, hour: 8, count: 5),
                    readFailed: true)]
    }

    func testCompletenessRecentComparison() {
        let result = PanoramaDeepeningPhase15
            .completenessRecentComparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        // 类·天：近段甲 30 + 乙 10 = 40，此前段
        // 甲 15 + 乙 30 = 45；应有均为 2 类 × 30 天。
        XCTAssertEqual(result.segments.map(\.categoryDays), [40, 45])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [60, 60])
        XCTAssertEqual(result.segments.map(\.daysInWindow), [30, 30])
        // 40/60≈67%，45/60=75%，相差未四舍五入
        // 8.333… 个百分点、渲染 8.3。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [67, 75])
        XCTAssertEqual(result.differencePoints ?? 0,
                       -8.333333333333334, accuracy: 0.000001)
        XCTAssertEqual(result.windowPoints, 86)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertEqual(result.readFailedCategoryNames, ["呼吸"])
        XCTAssertTrue(result.segments[0].line.contains(
            "近30天：完整度 67%（记录 40/60 类·天）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前30天：完整度 75%（记录 45/60 类·天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近30天比此前30天低，相差 8.3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("主睡眠只读近 186 天"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        // 覆盖：两段甲/乙都天天有记录，记录天数均 30 天。
        let coverage = PanoramaDeepeningPhase15
            .coverageRecentComparison(
                categories: sampleCategories(), now: now,
                calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [30, 30])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [100, 100])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 2])
        XCTAssertEqual(coverage.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(coverage.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
    }

    func testCoverageRecentComparisonPartial() {
        // 甲近段最后 6 天、此前段前 15 天；乙近段
        // 最后 3 天（与甲同日重叠）、此前段无记录。
        var a = dailyPoints(year: 2026, month: 12, day: 12, hour: 8,
                            count: 6)
        a += dailyPoints(year: 2026, month: 10, day: 19, hour: 8,
                         count: 15)
        let categories = [
            category("静息心率", points: a),
            category("血氧", points: dailyPoints(
                year: 2026, month: 12, day: 15, hour: 20, count: 3))]
        let coverage = PanoramaDeepeningPhase15
            .coverageRecentComparison(
                categories: categories, now: now, calendar: calendar)
        // 至少一类记录天数：近段 6 天（乙 3 天与甲
        // 重叠不重复算），此前段 15 天。
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [6, 15])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [20, 50])
        XCTAssertEqual(coverage.segments.map(\.coveredCategories),
                       [2, 1])
        XCTAssertEqual(coverage.segments[1].uncoveredNames, ["血氧"])
        XCTAssertEqual(coverage.differencePoints ?? 0, -30,
                       accuracy: 0.000001)
        XCTAssertTrue(coverage.segments[0].line.contains(
            "近30天：至少一类记录 6/30 天（20%），覆盖 2/2 类"))
        XCTAssertTrue(coverage.segments[1].line.contains(
            "此前30天：至少一类记录 15/30 天（50%），覆盖 1/2 类"
                + "；血氧该段暂无记录（缺失不等于正常）"))
        XCTAssertTrue(coverage.summaryLine.contains(
            "近30天比此前30天少，相差 30.0 个百分点"))
        // 完整度：近段类·天 6+3=9（15%），此前段
        // 15（25%），相差 10.0 个百分点。
        let completeness = PanoramaDeepeningPhase15
            .completenessRecentComparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [9, 15])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [15, 25])
        XCTAssertTrue(completeness.summaryLine.contains(
            "近30天比此前30天低，相差 10.0 个百分点"))
    }

    func testAnchoredOnlyOneSegmentAndEmptyAndAllFailed() {
        // 真实页面形状：只有零点日汇总锚点（12/8 起
        // 10 天至 12/17），全在近段；此前段无记录，
        // 明说不能对照、百分比 nil 不填零。
        let anchored = [category("静息心率", points: dailyPoints(
            year: 2026, month: 12, day: 8, hour: 0, count: 10))]
        let completeness = PanoramaDeepeningPhase15
            .completenessRecentComparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [10, 0])
        // 近段 10/30≈33%，此前段 nil。
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [33, nil])
        XCTAssertNil(completeness.differencePoints)
        XCTAssertEqual(completeness.windowPoints, 10)
        XCTAssertTrue(completeness.segments[1].line.contains(
            "此前30天：这 30 个完整日里暂无记录，"
                + "暂不能判断完整度（不填零，不等于没有记录）"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "此前30天暂无记录，两段不能对照"))
        let coverage = PanoramaDeepeningPhase15
            .coverageRecentComparison(
                categories: anchored, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [10, 0])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [33, nil])
        XCTAssertNil(coverage.differencePoints)
        XCTAssertTrue(coverage.summaryLine.contains(
            "此前30天暂无记录，两段不能对照"))
        // 空态：两段百分比 nil、明说暂不能判断，不报 0%。
        let empty = PanoramaDeepeningPhase15
            .completenessRecentComparison(
                categories: [category("静息心率", points: [])],
                now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertNil(empty.differencePoints)
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断"))
        XCTAssertTrue(empty.summaryLine.contains("不等于没有记录"))
        let emptyCoverage = PanoramaDeepeningPhase15
            .coverageRecentComparison(
                categories: [category("静息心率", points: [])],
                now: now, calendar: calendar)
        XCTAssertEqual(emptyCoverage.segments.map(\.recordedPercent),
                       [nil, nil])
        // 全读取失败：不进分母、暂不能判断。
        let failed = PanoramaDeepeningPhase15
            .completenessRecentComparison(
                categories: [category("静息心率", points: dailyPoints(
                    year: 2026, month: 12, day: 1, hour: 8, count: 5),
                    readFailed: true)],
                now: now, calendar: calendar)
        XCTAssertEqual(failed.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertEqual(failed.windowPoints, 0)
        XCTAssertEqual(failed.readFailedCategoryNames, ["静息心率"])
        XCTAssertTrue(failed.summaryLine.contains("读取失败"))
    }

    func testWindowAndSegmentBoundaries() {
        // 2026/10/19 为此前段首日、10/18 窗外，
        // 11/17 23:59 此前段末日，11/18 零点近段
        // 首日，12/17 23:59 近段末日，12/18 今天与
        // 未来排除，NaN 剔除不计数。
        let categories = [category("静息心率", points: [
            point(year: 2026, month: 10, day: 19, hour: 0),
            point(year: 2026, month: 10, day: 18, hour: 23, minute: 59),
            point(year: 2026, month: 11, day: 17, hour: 23, minute: 59),
            point(year: 2026, month: 11, day: 18, hour: 0),
            point(year: 2026, month: 12, day: 17, hour: 23, minute: 59),
            point(year: 2026, month: 12, day: 18, hour: 0),
            point(year: 2026, month: 12, day: 25, hour: 8),
            point(year: 2026, month: 12, day: 16, hour: 8,
                  value: .nan)])]
        let result = PanoramaDeepeningPhase15
            .completenessRecentComparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [2, 2])
        XCTAssertEqual(result.windowPoints, 4)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        // 两段均 2/30≈7%，相差 0.0 个百分点。
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [7, 7])
        XCTAssertEqual(result.differencePoints ?? -1, 0,
                       accuracy: 0.000001)
        XCTAssertTrue(result.summaryLine.contains(
            "两段相同，相差 0.0 个百分点"))
        let coverage = PanoramaDeepeningPhase15
            .coverageRecentComparison(
                categories: categories, now: now, calendar: calendar)
        XCTAssertEqual(coverage.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(coverage.segments.map(\.recordedPercent),
                       [7, 7])
    }
}
