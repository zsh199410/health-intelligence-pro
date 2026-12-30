import XCTest
@testable import HealthCore

final class PanoramaPhase7Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海）；
    /// 本周周一 12 月 14 日，完整日为 14–17 日共 4 天，
    /// 8 个完整周自 10 月 19 日起。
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

    /// 甲：10 月 19 日至 12 月 17 日天天有（60 天），另有今天与未来点；
    /// 乙：11 月 16 日至 12 月 17 日天天有（32 天）；丙读取失败不进分母。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 10, day: 19, count: 60)
        a.append(point(year: 2026, month: 12, day: 18, value: 61))
        a.append(point(year: 2026, month: 12, day: 20, value: 61))
        let b = dailyPoints(year: 2026, month: 11, day: 16, count: 32)
        return [category("静息心率", points: a),
                category("血氧", points: b),
                category("腕温", points: [], readFailed: true)]
    }

    func testCompletenessWeeklyCalendar() {
        let result = PanoramaPhase7.completenessWeeklyCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.elapsedDays),
                       [7, 7, 7, 7, 7, 7, 7, 7, 4])
        XCTAssertEqual(result.weeks.last?.isCurrentWeek, true)
        // 此前 4 周只有甲：7/14=50%；最近 4 周与本周两类全记：100%。
        XCTAssertEqual(result.weeks.map(\.completenessPercent),
                       [50, 50, 50, 50, 100, 100, 100, 100, 100])
        XCTAssertEqual(result.weeks.first?.categoryDays, 7)
        XCTAssertEqual(result.weeks.first?.possibleCategoryDays, 14)
        XCTAssertEqual(result.weeks.first?.weekdayPercent, 50)
        XCTAssertEqual(result.weeks.first?.weekendPercent, 50)
        // 本周完整日为周一至周四，无周末完整日。
        XCTAssertEqual(result.weeks.last?.weekdayPercent, 100)
        XCTAssertNil(result.weeks.last?.weekendPercent)
        XCTAssertTrue(result.weeks.last?.line.contains("完整度 100%")
                      ?? false)
        XCTAssertTrue(result.weeks.last?.line.contains("只算到昨日完整日")
                      ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "最近 4 个完整周完整度 100%"))
        XCTAssertTrue(result.summaryLine.contains(
            "比此前 4 周 50% 高约 50 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testCompletenessWeekdayWeekendSplitAndClose() {
        // 最近完整周（12 月 7 日起）两类都只记工作日：
        // 完整度 10/14≈71%，工作日 100%，周末 0%。
        let weekdays = dailyPoints(year: 2026, month: 12, day: 7, count: 5)
        let result = PanoramaPhase7.completenessWeeklyCalendar(
            categories: [category("静息心率", points: weekdays),
                         category("血氧", points: weekdays)],
            now: now, calendar: calendar)
        let recent = result.weeks[7]
        XCTAssertEqual(recent.completenessPercent, 71)
        XCTAssertEqual(recent.weekdayPercent, 100)
        XCTAssertEqual(recent.weekendPercent, 0)
        XCTAssertTrue(recent.line.contains("工作日 100%"))
        XCTAssertTrue(recent.line.contains("周末 0%"))
        // 此前各周无记录，行内明示缺失不等于正常。
        XCTAssertTrue(result.weeks.first?.line.contains("都没有记录")
                      ?? false)
        XCTAssertTrue(result.weeks.first?.line.contains("缺失不等于正常")
                      ?? false)

        // 两类 8 周全记：最近 4 周与此前 4 周同为 100%，基本接近。
        let full = dailyPoints(year: 2026, month: 10, day: 19, count: 56)
        let close = PanoramaPhase7.completenessWeeklyCalendar(
            categories: [category("静息心率", points: full),
                         category("血氧", points: full)],
            now: now, calendar: calendar)
        XCTAssertTrue(close.summaryLine.contains(
            "与此前 4 周 100% 基本接近"))
    }

    func testCoverageWeeklyCalendar() {
        let result = PanoramaPhase7.coverageWeeklyCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.elapsedDays),
                       [7, 7, 7, 7, 7, 7, 7, 7, 4])
        // 此前 4 周只覆盖甲 1 类，最近 4 周与本周覆盖 2 类。
        XCTAssertEqual(result.weeks.map(\.coveredCategories),
                       [1, 1, 1, 1, 2, 2, 2, 2, 2])
        XCTAssertEqual(result.weeks.map(\.coveragePercent),
                       [50, 50, 50, 50, 100, 100, 100, 100, 100])
        XCTAssertEqual(result.weeks.map(\.halfCoveredCategories),
                       [1, 1, 1, 1, 2, 2, 2, 2, 2])
        XCTAssertEqual(result.weeks.map(\.fullCategories),
                       [1, 1, 1, 1, 2, 2, 2, 2, 2])
        XCTAssertEqual(result.weeks.first?.uncoveredNames, ["血氧"])
        XCTAssertTrue(result.weeks.first?.line.contains("覆盖 1/2 类（50%）")
                      ?? false)
        XCTAssertTrue(result.weeks.first?.line.contains("血氧暂无记录")
                      ?? false)
        XCTAssertTrue(result.weeks.last?.line.contains(
            "覆盖类数不与整周直接比") ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "最近 4 个完整周平均覆盖 2 类"))
        XCTAssertTrue(result.summaryLine.contains("此前 4 周平均 1 类"))
        XCTAssertTrue(result.summaryLine.contains("本周至今覆盖 2/2 类"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
    }

    func testCoverageHalfThresholdEmptyAndAllReadFailed() {
        // 最近完整周：甲记 3 天（不足半周）、乙记 4 天（记满半周）。
        let a = dailyPoints(year: 2026, month: 12, day: 7, count: 3)
        let b = dailyPoints(year: 2026, month: 12, day: 7, count: 4)
        let result = PanoramaPhase7.coverageWeeklyCalendar(
            categories: [category("静息心率", points: a),
                         category("血氧", points: b)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks[7].coveredCategories, 2)
        XCTAssertEqual(result.weeks[7].halfCoveredCategories, 1)
        XCTAssertEqual(result.weeks[7].fullCategories, 0)
        XCTAssertTrue(result.weeks[7].line.contains("1 类记满半周"))
        XCTAssertTrue(result.weeks[7].line.contains("0 类每天都有"))

        // 都暂无记录：完整度与覆盖都明说缺失不等于正常。
        let empty = [category("静息心率", points: []),
                     category("HRV", points: [
                         point(year: 2026, month: 12, day: 25)])]
        let completeness = PanoramaPhase7.completenessWeeklyCalendar(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(completeness.weeks.last?.completenessPercent, 0)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近 8 个完整周都暂无记录"))
        XCTAssertTrue(completeness.summaryLine.contains("缺失不等于正常"))
        let coverage = PanoramaPhase7.coverageWeeklyCalendar(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(coverage.weeks.last?.coveredCategories, 0)
        XCTAssertTrue(coverage.summaryLine.contains(
            "近 8 个完整周都暂无记录"))
        XCTAssertTrue(coverage.summaryLine.contains("不是健康分数"))

        // 周一当天：本周完整日 0 天，先不判断。
        let monday = calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 14, hour: 12))!
        let mondayResult = PanoramaPhase7.completenessWeeklyCalendar(
            categories: sampleCategories(), now: monday, calendar: calendar)
        XCTAssertEqual(mondayResult.weeks.last?.elapsedDays, 0)
        XCTAssertNil(mondayResult.weeks.last?.completenessPercent)
        XCTAssertTrue(mondayResult.weeks.last?.line.contains(
            "还没有完整日") ?? false)

        // 全部读取失败：百分比为 nil，不判断，不等于没有记录。
        let failed = [category("血氧", points: [], readFailed: true)]
        let failedCompleteness = PanoramaPhase7.completenessWeeklyCalendar(
            categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCompleteness.weeks.last?.completenessPercent)
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "暂不能判断记录完整度"))
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "不等于没有记录"))
        let failedCoverage = PanoramaPhase7.coverageWeeklyCalendar(
            categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCoverage.weeks.last?.coveragePercent)
        XCTAssertTrue(failedCoverage.summaryLine.contains(
            "暂不能判断覆盖到几类"))
    }
}
