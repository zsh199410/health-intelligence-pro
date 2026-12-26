import XCTest
@testable import HealthCore

final class PanoramaPhase4Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海），本周自 12 月 14 日周一起。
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

    func testFreshnessWeeklyCalendarAndStale() {
        // 甲：上周 12-7…13 共 7 天 + 本周 12-14…18 共 5 天（同日重复、
        // 未来点不计）；乙：上周 12-10、11 两天，距今 7 天算停更；
        // 丙读取失败不进分母。
        var a = dailyPoints(year: 2026, month: 12, day: 7, count: 12)
        a.append(point(year: 2026, month: 12, day: 18, value: 61))
        a.append(point(year: 2026, month: 12, day: 20, value: 61))
        let b = [point(year: 2026, month: 12, day: 10),
                 point(year: 2026, month: 12, day: 11)]
        let result = PanoramaPhase4.freshnessCalendar(
            categories: [category("静息心率", points: a),
                         category("血氧", points: b),
                         category("腕温", points: [], readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 8)
        XCTAssertEqual(result.weeks[0].weekStart,
                       calendar.date(from: DateComponents(
                           year: 2026, month: 10, day: 26))!)
        let lastWeek = result.weeks[6]
        XCTAssertEqual(lastWeek.activeCategories, 2)
        XCTAssertEqual(lastWeek.totalCategories, 2)
        XCTAssertEqual(lastWeek.categoryDays, 9)
        XCTAssertTrue(lastWeek.line.contains("12月7日起一周"))
        XCTAssertTrue(lastWeek.line.contains("2 类指标中 2 类有更新"))
        let current = result.weeks[7]
        XCTAssertTrue(current.isCurrentWeek)
        XCTAssertEqual(current.activeCategories, 1)
        XCTAssertEqual(current.categoryDays, 5)
        XCTAssertTrue(current.line.contains("本周至今（12月14日起）"))
        XCTAssertTrue(current.line.contains("不与整周直接比"))
        XCTAssertEqual(result.staleCategoryNames, ["血氧"])
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertTrue(result.summaryLine.contains("血氧已 7 天以上未更新"))
        XCTAssertTrue(result.summaryLine.contains("没更新不等于身体异常"))
    }

    func testFreshnessEmptyAndAllReadFailed() {
        // 甲暂无记录、乙最近记录 11-1：都算停更；无记录周明说。
        let result = PanoramaPhase4.freshnessCalendar(
            categories: [category("静息心率", points: []),
                         category("HRV", points: [
                             point(year: 2026, month: 11, day: 1)])],
            now: now, calendar: calendar)
        XCTAssertEqual(result.staleCategoryNames, ["静息心率", "HRV"])
        XCTAssertTrue(result.weeks[7].line.contains("2 类指标都没有记录"))
        XCTAssertTrue(result.weeks[7].line.contains("不等于身体异常"))

        // 全部读取失败：不判断新鲜度，不等于没有记录。
        let failed = PanoramaPhase4.freshnessCalendar(
            categories: [category("血氧", points: [], readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(failed.weeks[7].totalCategories, 0)
        XCTAssertTrue(failed.summaryLine.contains("暂不能判断更新情况"))
        XCTAssertTrue(failed.summaryLine.contains("不等于没有记录"))
        XCTAssertTrue(failed.staleCategoryNames.isEmpty)
    }

    func testCoverageTrendImproving() {
        // 近 4 整周（11-16 起）24 天 = 86%，此前 4 周（10-19 起）
        // 14 天 = 50%，差 +36 个百分点。
        let points = dailyPoints(year: 2026, month: 11, day: 16, count: 24)
            + dailyPoints(year: 2026, month: 10, day: 19, count: 14)
        let rows = PanoramaPhase4.coverageTrend(
            categories: [category("静息心率", points: points)],
            now: now, calendar: calendar)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].recentDays, 24)
        XCTAssertEqual(rows[0].priorDays, 14)
        XCTAssertEqual(rows[0].deltaPoints, 36)
        XCTAssertTrue(rows[0].line.contains("近 4 个完整周覆盖 24/28 天（86%）"))
        XCTAssertTrue(rows[0].line.contains("此前 4 周 14/28 天（50%）"))
        XCTAssertTrue(rows[0].line.contains("+36 个百分点"))
        XCTAssertTrue(rows[0].line.contains("记录更齐了"))
        XCTAssertTrue(rows[0].line.contains("不代表身体好坏"))
    }

    func testCoverageTrendCloseEmptyAndReadFailed() {
        // 乙近段 13 天（46%）vs 前段 14 天（50%）：-4 个百分点基本接近；
        // 丙两段都无记录；丁读取失败。
        let b = dailyPoints(year: 2026, month: 11, day: 16, count: 13)
            + dailyPoints(year: 2026, month: 10, day: 19, count: 14)
        let rows = PanoramaPhase4.coverageTrend(
            categories: [category("HRV", points: b),
                         category("血氧", points: []),
                         category("腕温", points: [], readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(rows[0].deltaPoints, -4)
        XCTAssertTrue(rows[0].line.contains("-4 个百分点"))
        XCTAssertTrue(rows[0].line.contains("基本接近"))
        XCTAssertEqual(rows[1].deltaPoints, 0)
        XCTAssertTrue(rows[1].line.contains("近 8 个完整周都暂无记录"))
        XCTAssertTrue(rows[1].line.contains("缺失不等于正常"))
        XCTAssertNil(rows[2].deltaPoints)
        XCTAssertTrue(rows[2].line.contains("读取失败"))
        XCTAssertTrue(rows[2].line.contains("不等于没有记录"))
    }

    func testCoverageTrendWindowBoundaries() {
        // 本周（12-14 起）与未来点不进窗；12-13 是近段最后一天计入，
        // 10-18 在前段（10-19 起）之前不计。
        var points = dailyPoints(year: 2026, month: 12, day: 14, count: 5)
        points.append(point(year: 2026, month: 12, day: 13))
        points.append(point(year: 2026, month: 10, day: 18))
        points.append(point(year: 2026, month: 12, day: 25))
        let rows = PanoramaPhase4.coverageTrend(
            categories: [category("呼吸频率", points: points)],
            now: now, calendar: calendar)
        XCTAssertEqual(rows[0].recentDays, 1)
        XCTAssertEqual(rows[0].priorDays, 0)
        XCTAssertEqual(rows[0].deltaPoints, 4)
        XCTAssertTrue(rows[0].line.contains("覆盖 1/28 天（4%）"))
    }
}
