import XCTest
@testable import HealthCore

final class PanoramaPhase6Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海）；
    /// 本季完整日为 12 月 1–17 日共 17 天。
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

    /// 甲：去年冬 90 天、秋 91 天、本季 17 天全记，另有今天与未来点；
    /// 乙：秋记 45 天、本季 17 天全记；丙读取失败不进分母。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2025, month: 12, day: 1, count: 90)
            + dailyPoints(year: 2026, month: 9, day: 1, count: 91)
            + dailyPoints(year: 2026, month: 12, day: 1, count: 17)
        a.append(point(year: 2026, month: 12, day: 18, value: 61))
        a.append(point(year: 2026, month: 12, day: 20, value: 61))
        let b = dailyPoints(year: 2026, month: 9, day: 1, count: 45)
            + dailyPoints(year: 2026, month: 12, day: 1, count: 17)
        return [category("静息心率", points: a),
                category("血氧", points: b),
                category("腕温", points: [], readFailed: true)]
    }

    func testCompletenessSeasonalTrend() {
        let result = PanoramaPhase6.completenessSeasonalTrend(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.seasons.count, 5)
        XCTAssertEqual(result.seasons.map(\.elapsedDays),
                       [90, 92, 92, 91, 17])
        XCTAssertEqual(result.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.isCurrentSeason, true)
        // 去年冬 90/180=50%，春夏无记录，秋 136/182≈75%，本季 34/34=100%。
        XCTAssertEqual(result.seasons.map(\.completenessPercent),
                       [50, 0, 0, 75, 100])
        XCTAssertEqual(result.seasons[3].categoryDays, 136)
        XCTAssertEqual(result.seasons[3].possibleCategoryDays, 182)
        XCTAssertTrue(result.seasons[1].line.contains("都没有记录"))
        XCTAssertTrue(result.seasons[1].line.contains("缺失不等于正常"))
        XCTAssertTrue(result.seasons.last?.line.contains("完整度 100%")
                      ?? false)
        XCTAssertTrue(result.seasons.last?.line.contains("只算到昨日完整日")
                      ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains("本季完整度 100%"))
        XCTAssertTrue(result.summaryLine.contains(
            "比上一季 75% 高约 25 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "比去年同季 50% 高约 50 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testCompletenessCloseAndInsufficientCurrentSeason() {
        // 本季与上一季同为 50%：基本接近。
        let a = dailyPoints(year: 2026, month: 9, day: 1, count: 91)
            + dailyPoints(year: 2026, month: 12, day: 1, count: 17)
        let close = PanoramaPhase6.completenessSeasonalTrend(
            categories: [category("静息心率", points: a),
                         category("血氧", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(close.seasons.last?.completenessPercent, 50)
        XCTAssertTrue(close.summaryLine.contains("与上一季 50% 基本接近"))
        XCTAssertTrue(close.summaryLine.contains(
            "比去年同季 0% 高约 50 个百分点"))

        // 12 月 10 日：本季完整日 9 天，不满 14 天暂不对照。
        let early = calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 10, hour: 12))!
        let insufficient = PanoramaPhase6.completenessSeasonalTrend(
            categories: sampleCategories(), now: early, calendar: calendar)
        XCTAssertEqual(insufficient.seasons.last?.elapsedDays, 9)
        XCTAssertTrue(insufficient.summaryLine.contains("还不满 14 天"))
        XCTAssertTrue(insufficient.summaryLine.contains("暂不与上一季"))
    }

    func testCoverageSeasonalTrend() {
        let result = PanoramaPhase6.coverageSeasonalTrend(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.seasons.map(\.elapsedDays),
                       [90, 92, 92, 91, 17])
        // 去年冬覆盖甲 1 类，春夏 0 类，秋与本季覆盖 2 类。
        XCTAssertEqual(result.seasons.map(\.coveredCategories),
                       [1, 0, 0, 2, 2])
        XCTAssertEqual(result.seasons.map(\.coveragePercent),
                       [50, 0, 0, 100, 100])
        // 记满半季：去年冬甲 1 类；秋甲全记、乙 45 天不足 91 天一半；
        // 本季两类全记。
        XCTAssertEqual(result.seasons.map(\.halfCoveredCategories),
                       [1, 0, 0, 1, 2])
        XCTAssertEqual(result.seasons.first?.uncoveredNames, ["血氧"])
        XCTAssertTrue(result.seasons.first?.line.contains("覆盖 1/2 类（50%）")
                      ?? false)
        XCTAssertTrue(result.seasons.first?.line.contains("血氧暂无记录")
                      ?? false)
        XCTAssertTrue(result.seasons.last?.line.contains(
            "覆盖类数不与整季直接比") ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains("本季至今覆盖 2/2 类"))
        XCTAssertTrue(result.summaryLine.contains("上一季整季覆盖 2/2 类"))
        XCTAssertTrue(result.summaryLine.contains("去年同季整季覆盖 1/2 类"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
    }

    func testSeasonalEmptyAndAllReadFailed() {
        // 都暂无记录：完整度与覆盖都明说缺失不等于正常。
        let empty = [category("静息心率", points: []),
                     category("HRV", points: [
                         point(year: 2026, month: 12, day: 25)])]
        let completeness = PanoramaPhase6.completenessSeasonalTrend(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(completeness.seasons.last?.completenessPercent, 0)
        XCTAssertTrue(completeness.summaryLine.contains("近五季都暂无记录"))
        XCTAssertTrue(completeness.summaryLine.contains("缺失不等于正常"))
        let coverage = PanoramaPhase6.coverageSeasonalTrend(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(coverage.seasons.last?.coveredCategories, 0)
        XCTAssertTrue(coverage.summaryLine.contains("近五季都暂无记录"))
        XCTAssertTrue(coverage.summaryLine.contains("不是健康分数"))

        // 全部读取失败：百分比为 nil，不判断，不等于没有记录。
        let failed = [category("血氧", points: [], readFailed: true)]
        let failedCompleteness = PanoramaPhase6.completenessSeasonalTrend(
            categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCompleteness.seasons.last?.completenessPercent)
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "暂不能判断记录完整度"))
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "不等于没有记录"))
        let failedCoverage = PanoramaPhase6.coverageSeasonalTrend(
            categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCoverage.seasons.last?.coveragePercent)
        XCTAssertTrue(failedCoverage.summaryLine.contains(
            "暂不能判断覆盖到几类"))
    }
}
