import XCTest
@testable import HealthCore

final class PanoramaPhase8Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海）；
    /// 本月完整日为 12 月 1–17 日共 17 天，
    /// 6 个完整月为 2026 年 6–11 月。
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

    /// 甲：6 月 1 日至 12 月 17 日天天有（200 天），另有今天与未来点；
    /// 乙：9 月 1 日至 12 月 17 日天天有（108 天）；丙读取失败不进分母。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 6, day: 1, count: 200)
        a.append(point(year: 2026, month: 12, day: 18, value: 61))
        a.append(point(year: 2026, month: 12, day: 20, value: 61))
        let b = dailyPoints(year: 2026, month: 9, day: 1, count: 108)
        return [category("静息心率", points: a),
                category("血氧", points: b),
                category("腕温", points: [], readFailed: true)]
    }

    func testCompletenessMonthlyCalendar() {
        let result = PanoramaPhase8.completenessMonthlyCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 7)
        // 6–11 月天数 30/31/31/30/31/30，本月完整日 17 天。
        XCTAssertEqual(result.months.map(\.elapsedDays),
                       [30, 31, 31, 30, 31, 30, 17])
        XCTAssertEqual(result.months.last?.isCurrentMonth, true)
        // 此前 3 个月只有甲：50%；最近 3 个月与本月两类全记：100%。
        XCTAssertEqual(result.months.map(\.completenessPercent),
                       [50, 50, 50, 100, 100, 100, 100])
        XCTAssertEqual(result.months.first?.categoryDays, 30)
        XCTAssertEqual(result.months.first?.possibleCategoryDays, 60)
        XCTAssertEqual(result.months.first?.firstHalfPercent, 50)
        XCTAssertEqual(result.months.first?.secondHalfPercent, 50)
        // 本月上半月 15 天、下半月完整日 2 天，两类全记。
        XCTAssertEqual(result.months.last?.firstHalfPercent, 100)
        XCTAssertEqual(result.months.last?.secondHalfPercent, 100)
        XCTAssertTrue(result.months.first?.line.contains("2026年6月")
                      ?? false)
        XCTAssertTrue(result.months.last?.line.contains("完整度 100%")
                      ?? false)
        XCTAssertTrue(result.months.last?.line.contains("只算到昨日完整日")
                      ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "最近 3 个完整月完整度 100%"))
        XCTAssertTrue(result.summaryLine.contains(
            "比此前 3 个月 50% 高约 50 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testCompletenessHalfSplitAndClose() {
        // 最近完整月（11 月）两类都只记上半月 1–15 日：
        // 完整度 30/60=50%，上半月 100%，下半月 0%。
        let firstHalf = dailyPoints(year: 2026, month: 11, day: 1,
                                    count: 15)
        let result = PanoramaPhase8.completenessMonthlyCalendar(
            categories: [category("静息心率", points: firstHalf),
                         category("血氧", points: firstHalf)],
            now: now, calendar: calendar)
        let recent = result.months[5]
        XCTAssertEqual(recent.completenessPercent, 50)
        XCTAssertEqual(recent.firstHalfPercent, 100)
        XCTAssertEqual(recent.secondHalfPercent, 0)
        XCTAssertTrue(recent.line.contains("上半月 100%"))
        XCTAssertTrue(recent.line.contains("下半月 0%"))
        // 此前各月无记录，行内明示缺失不等于正常。
        XCTAssertTrue(result.months.first?.line.contains("都没有记录")
                      ?? false)
        XCTAssertTrue(result.months.first?.line.contains("缺失不等于正常")
                      ?? false)

        // 两类 6 个完整月全记：最近 3 个月与此前 3 个月同为
        // 100%，基本接近。6 月 1 日至 11 月 30 日共 183 天。
        let full = dailyPoints(year: 2026, month: 6, day: 1, count: 183)
        let close = PanoramaPhase8.completenessMonthlyCalendar(
            categories: [category("静息心率", points: full),
                         category("血氧", points: full)],
            now: now, calendar: calendar)
        XCTAssertTrue(close.summaryLine.contains(
            "与此前 3 个月 100% 基本接近"))
    }

    func testCoverageMonthlyCalendar() {
        let result = PanoramaPhase8.coverageMonthlyCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.elapsedDays),
                       [30, 31, 31, 30, 31, 30, 17])
        // 此前 3 个月只覆盖甲 1 类，最近 3 个月与本月覆盖 2 类。
        XCTAssertEqual(result.months.map(\.coveredCategories),
                       [1, 1, 1, 2, 2, 2, 2])
        XCTAssertEqual(result.months.map(\.coveragePercent),
                       [50, 50, 50, 100, 100, 100, 100])
        XCTAssertEqual(result.months.map(\.halfCoveredCategories),
                       [1, 1, 1, 2, 2, 2, 2])
        XCTAssertEqual(result.months.map(\.fullCategories),
                       [1, 1, 1, 2, 2, 2, 2])
        XCTAssertEqual(result.months.first?.uncoveredNames, ["血氧"])
        XCTAssertTrue(result.months.first?.line.contains("覆盖 1/2 类（50%）")
                      ?? false)
        XCTAssertTrue(result.months.first?.line.contains("血氧暂无记录")
                      ?? false)
        XCTAssertTrue(result.months.last?.line.contains(
            "覆盖类数不与整月直接比") ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "最近 3 个完整月平均覆盖 2 类"))
        XCTAssertTrue(result.summaryLine.contains("此前 3 个月平均 1 类"))
        XCTAssertTrue(result.summaryLine.contains("本月至今覆盖 2/2 类"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
    }

    func testCoverageHalfThresholdEmptyAndAllReadFailed() {
        // 最近完整月（11 月 30 天）：甲记 10 天（不足半月）、
        // 乙记 15 天（记满半月）。
        let a = dailyPoints(year: 2026, month: 11, day: 1, count: 10)
        let b = dailyPoints(year: 2026, month: 11, day: 1, count: 15)
        let result = PanoramaPhase8.coverageMonthlyCalendar(
            categories: [category("静息心率", points: a),
                         category("血氧", points: b)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.months[5].coveredCategories, 2)
        XCTAssertEqual(result.months[5].halfCoveredCategories, 1)
        XCTAssertEqual(result.months[5].fullCategories, 0)
        XCTAssertTrue(result.months[5].line.contains("1 类记满半月"))
        XCTAssertTrue(result.months[5].line.contains("0 类每天都有"))

        // 都暂无记录：完整度与覆盖都明说缺失不等于正常。
        let empty = [category("静息心率", points: []),
                     category("HRV", points: [
                         point(year: 2026, month: 12, day: 25)])]
        let completeness = PanoramaPhase8.completenessMonthlyCalendar(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(completeness.months.last?.completenessPercent, 0)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近 6 个完整月都暂无记录"))
        XCTAssertTrue(completeness.summaryLine.contains("缺失不等于正常"))
        let coverage = PanoramaPhase8.coverageMonthlyCalendar(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(coverage.months.last?.coveredCategories, 0)
        XCTAssertTrue(coverage.summaryLine.contains(
            "近 6 个完整月都暂无记录"))
        XCTAssertTrue(coverage.summaryLine.contains("不是健康分数"))

        // 月初当天：本月完整日 0 天，先不判断。
        let monthStart = calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 1, hour: 12))!
        let startResult = PanoramaPhase8.completenessMonthlyCalendar(
            categories: sampleCategories(), now: monthStart,
            calendar: calendar)
        XCTAssertEqual(startResult.months.last?.elapsedDays, 0)
        XCTAssertNil(startResult.months.last?.completenessPercent)
        XCTAssertTrue(startResult.months.last?.line.contains(
            "还没有完整日") ?? false)

        // 全部读取失败：百分比为 nil，不判断，不等于没有记录。
        let failed = [category("血氧", points: [], readFailed: true)]
        let failedCompleteness = PanoramaPhase8.completenessMonthlyCalendar(
            categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCompleteness.months.last?.completenessPercent)
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "暂不能判断记录完整度"))
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "不等于没有记录"))
        let failedCoverage = PanoramaPhase8.coverageMonthlyCalendar(
            categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCoverage.months.last?.coveragePercent)
        XCTAssertTrue(failedCoverage.summaryLine.contains(
            "暂不能判断覆盖到几类"))
    }
}
