import XCTest
@testable import HealthCore

final class PanoramaPhase9Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海）；
    /// 本季为第 4 季度，完整日为 10 月 1 日至 12 月 17 日
    /// 共 78 天，3 个完整季度为 2026 年第 1–3 季度。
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

    /// 甲：1 月 1 日至 12 月 17 日天天有（351 天），另有今天与未来点；
    /// 乙：7 月 1 日至 12 月 17 日天天有（170 天）；丙读取失败不进分母。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 1, day: 1, count: 351)
        a.append(point(year: 2026, month: 12, day: 18, value: 61))
        a.append(point(year: 2026, month: 12, day: 20, value: 61))
        let b = dailyPoints(year: 2026, month: 7, day: 1, count: 170)
        return [category("静息心率", points: a),
                category("血氧", points: b),
                category("腕温", points: [], readFailed: true)]
    }

    func testCompletenessQuarterlyCalendar() {
        let result = PanoramaPhase9.completenessQuarterlyCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.count, 4)
        // 第 1–3 季度天数 90/91/92，本季完整日 78 天。
        XCTAssertEqual(result.quarters.map(\.elapsedDays),
                       [90, 91, 92, 78])
        XCTAssertEqual(result.quarters.last?.isCurrentQuarter, true)
        // 前两个完整季度只有甲：50%；最近完整季度与本季两类全记：100%。
        XCTAssertEqual(result.quarters.map(\.completenessPercent),
                       [50, 50, 100, 100])
        XCTAssertEqual(result.quarters.first?.categoryDays, 90)
        XCTAssertEqual(result.quarters.first?.possibleCategoryDays, 180)
        XCTAssertEqual(result.quarters.first?.monthPercents, [50, 50, 50])
        // 本季首月/次月整月、末月完整日 17 天，两类全记。
        XCTAssertEqual(result.quarters.last?.monthPercents,
                       [100, 100, 100])
        XCTAssertTrue(result.quarters.first?.line.contains(
            "2026年第1季度（1–3月）") ?? false)
        XCTAssertTrue(result.quarters.last?.line.contains("完整度 100%")
                      ?? false)
        XCTAssertTrue(result.quarters.last?.line.contains("只算到昨日完整日")
                      ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "最近一个完整季度完整度 100%"))
        XCTAssertTrue(result.summaryLine.contains(
            "比上一个完整季度 50% 高约 50 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testCompletenessMonthSplitAndClose() {
        // 最近完整季度（第 3 季度）两类都只记首月 7 月：
        // 完整度 62/184≈34%，首月 100%，次月与末月 0%。
        let firstMonth = dailyPoints(year: 2026, month: 7, day: 1,
                                     count: 31)
        let result = PanoramaPhase9.completenessQuarterlyCalendar(
            categories: [category("静息心率", points: firstMonth),
                         category("血氧", points: firstMonth)],
            now: now, calendar: calendar)
        let recent = result.quarters[2]
        XCTAssertEqual(recent.completenessPercent, 34)
        XCTAssertEqual(recent.monthPercents, [100, 0, 0])
        XCTAssertTrue(recent.line.contains("首月 100%"))
        XCTAssertTrue(recent.line.contains("末月 0%"))
        // 此前各季无记录，行内明示缺失不等于正常。
        XCTAssertTrue(result.quarters.first?.line.contains("都没有记录")
                      ?? false)
        XCTAssertTrue(result.quarters.first?.line.contains("缺失不等于正常")
                      ?? false)

        // 两类 3 个完整季度全记：最近与上一个完整季度同为
        // 100%，基本接近。1 月 1 日至 9 月 30 日共 273 天。
        let full = dailyPoints(year: 2026, month: 1, day: 1, count: 273)
        let close = PanoramaPhase9.completenessQuarterlyCalendar(
            categories: [category("静息心率", points: full),
                         category("血氧", points: full)],
            now: now, calendar: calendar)
        XCTAssertTrue(close.summaryLine.contains(
            "与上一个完整季度 100% 基本接近"))
    }

    func testCoverageQuarterlyCalendar() {
        let result = PanoramaPhase9.coverageQuarterlyCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.elapsedDays),
                       [90, 91, 92, 78])
        // 前两个完整季度只覆盖甲 1 类，最近完整季度与本季覆盖 2 类。
        XCTAssertEqual(result.quarters.map(\.coveredCategories),
                       [1, 1, 2, 2])
        XCTAssertEqual(result.quarters.map(\.coveragePercent),
                       [50, 50, 100, 100])
        XCTAssertEqual(result.quarters.map(\.halfCoveredCategories),
                       [1, 1, 2, 2])
        XCTAssertEqual(result.quarters.map(\.fullCategories),
                       [1, 1, 2, 2])
        XCTAssertEqual(result.quarters.first?.uncoveredNames, ["血氧"])
        XCTAssertTrue(result.quarters.first?.line.contains(
            "覆盖 1/2 类（50%）") ?? false)
        XCTAssertTrue(result.quarters.first?.line.contains("血氧暂无记录")
                      ?? false)
        XCTAssertTrue(result.quarters.last?.line.contains(
            "覆盖类数不与整季直接比") ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "最近一个完整季度覆盖 2 类"))
        XCTAssertTrue(result.summaryLine.contains(
            "上一个完整季度覆盖 1 类"))
        XCTAssertTrue(result.summaryLine.contains("本季至今覆盖 2/2 类"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
    }

    func testCoverageHalfThresholdEmptyAndAllReadFailed() {
        // 最近完整季度（第 3 季度 92 天）：甲记 30 天（不足半季）、
        // 乙记 46 天（记满半季）。
        let a = dailyPoints(year: 2026, month: 7, day: 1, count: 30)
        let b = dailyPoints(year: 2026, month: 7, day: 1, count: 46)
        let result = PanoramaPhase9.coverageQuarterlyCalendar(
            categories: [category("静息心率", points: a),
                         category("血氧", points: b)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.quarters[2].coveredCategories, 2)
        XCTAssertEqual(result.quarters[2].halfCoveredCategories, 1)
        XCTAssertEqual(result.quarters[2].fullCategories, 0)
        XCTAssertTrue(result.quarters[2].line.contains("1 类记满半季"))
        XCTAssertTrue(result.quarters[2].line.contains("0 类每天都有"))

        // 都暂无记录：完整度与覆盖都明说缺失不等于正常。
        let empty = [category("静息心率", points: []),
                     category("HRV", points: [
                         point(year: 2026, month: 12, day: 25)])]
        let completeness = PanoramaPhase9.completenessQuarterlyCalendar(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(completeness.quarters.last?.completenessPercent, 0)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近 3 个完整季度都暂无记录"))
        XCTAssertTrue(completeness.summaryLine.contains("缺失不等于正常"))
        let coverage = PanoramaPhase9.coverageQuarterlyCalendar(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(coverage.quarters.last?.coveredCategories, 0)
        XCTAssertTrue(coverage.summaryLine.contains(
            "近 3 个完整季度都暂无记录"))
        XCTAssertTrue(coverage.summaryLine.contains("不是健康分数"))

        // 季初当天：本季完整日 0 天，先不判断；末月尚无完整日为 nil。
        let quarterStart = calendar.date(from: DateComponents(
            year: 2026, month: 10, day: 1, hour: 12))!
        let startResult = PanoramaPhase9.completenessQuarterlyCalendar(
            categories: sampleCategories(), now: quarterStart,
            calendar: calendar)
        XCTAssertEqual(startResult.quarters.last?.elapsedDays, 0)
        XCTAssertNil(startResult.quarters.last?.completenessPercent)
        XCTAssertEqual(startResult.quarters.last?.monthPercents,
                       [nil, nil, nil])
        XCTAssertTrue(startResult.quarters.last?.line.contains(
            "还没有完整日") ?? false)

        // 全部读取失败：百分比为 nil，不判断，不等于没有记录。
        let failed = [category("血氧", points: [], readFailed: true)]
        let failedCompleteness =
            PanoramaPhase9.completenessQuarterlyCalendar(
                categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCompleteness.quarters.last?.completenessPercent)
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "暂不能判断记录完整度"))
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "不等于没有记录"))
        let failedCoverage = PanoramaPhase9.coverageQuarterlyCalendar(
            categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCoverage.quarters.last?.coveragePercent)
        XCTAssertTrue(failedCoverage.summaryLine.contains(
            "暂不能判断覆盖到几类"))
    }
}
