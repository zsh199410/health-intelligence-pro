import XCTest
@testable import HealthCore

final class PanoramaPhase3Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(daysAgo: Int, value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(byAdding: .day, value: -daysAgo,
                                             to: now)!,
                   value: value)
    }

    private func point(year: Int, month: Int, day: Int,
                       value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12))!, value: value)
    }

    private func category(_ name: String, points: [TrendPoint],
                          readFailed: Bool = false)
        -> PanoramaDeepening.CategoryInput {
        .init(name: name, points: points, readFailed: readFailed,
              formatValue: { "\(Int($0.rounded()))" })
    }

    func testCorrelationPerfectPositive() {
        // 20 天：乙 = 2 × 甲，r = 1.00。
        let a = (0..<20).map { point(daysAgo: $0, value: Double(50 + $0)) }
        let b = (0..<20).map { point(daysAgo: $0, value: Double(100 + 2 * $0)) }
        let hints = PanoramaPhase3.correlationHints(
            categories: [category("静息心率", points: a),
                         category("呼吸频率", points: b)],
            now: now, calendar: calendar)
        XCTAssertEqual(hints.count, 1)
        XCTAssertTrue(hints[0].contains("共同记录的 20 天"))
        XCTAssertTrue(hints[0].contains("较强同向同步"))
        XCTAssertTrue(hints[0].contains("相关系数 1.00"))
        XCTAssertTrue(hints[0].contains("不等于因果"))
    }

    func testCorrelationNegativeAndSameDayMedian() {
        // 16 天反向；甲每天两点（中位数取均值）不冒充天数。
        var a: [TrendPoint] = []
        for day in 0..<16 {
            a.append(point(daysAgo: day, value: Double(60 + day)))
            a.append(point(daysAgo: day, value: Double(62 + day)))
        }
        let b = (0..<16).map { point(daysAgo: $0, value: Double(80 - $0)) }
        let hints = PanoramaPhase3.correlationHints(
            categories: [category("静息心率", points: a),
                         category("HRV", points: b)],
            now: now, calendar: calendar)
        XCTAssertEqual(hints.count, 1)
        XCTAssertTrue(hints[0].contains("共同记录的 16 天"))
        XCTAssertTrue(hints[0].contains("反向同步"))
        XCTAssertTrue(hints[0].contains("相关系数 -1.00"))
    }

    func testCorrelationWeakAndInsufficient() {
        // 乙恒定交替、与甲线性无关方向：|r| 小，不提示但已判断 1 对。
        let a = (0..<20).map { point(daysAgo: $0, value: Double(50 + $0)) }
        let b = (0..<20).map {
            point(daysAgo: $0, value: $0.isMultiple(of: 2) ? 10 : 20)
        }
        let weak = PanoramaPhase3.correlationHints(
            categories: [category("甲", points: a), category("乙", points: b)],
            now: now, calendar: calendar)
        XCTAssertEqual(weak.count, 1)
        XCTAssertTrue(weak[0].contains("已判断 1 对"))
        XCTAssertTrue(weak[0].contains("未见较强同步"))

        // 共同记录只有 10 天：不足 14 天不判断。
        let short = PanoramaPhase3.correlationHints(
            categories: [category("甲", points: Array(a.prefix(10))),
                         category("乙", points: Array(b.prefix(10)))],
            now: now, calendar: calendar)
        XCTAssertTrue(short[0].contains("共同记录都不足 14 天"))
    }

    func testSeasonalComparisonHigher() {
        // 本季 10 月起 20 天恒 66，上季 7 月起 20 天恒 60：+10%。
        var points: [TrendPoint] = []
        for day in 1...20 {
            points.append(point(year: 2026, month: 10, day: day, value: 66))
            points.append(point(year: 2026, month: 7, day: day, value: 60))
        }
        let rows = PanoramaPhase3.seasonalComparison(
            categories: [category("静息心率", points: points)],
            now: now, calendar: calendar)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].currentDays, 20)
        XCTAssertEqual(rows[0].previousDays, 20)
        XCTAssertTrue(rows[0].line.contains("本季（10–12月）至今中位数 66（20 天）"))
        XCTAssertTrue(rows[0].line.contains("上季同长度 60（20 天）"))
        XCTAssertTrue(rows[0].line.contains("+10%"))
        XCTAssertTrue(rows[0].line.contains("高于上季"))
        XCTAssertTrue(rows[0].line.contains("不判断好坏"))
    }

    func testSeasonalInsufficientAndReadFailed() {
        // 本季只有 5 天：不足 14 天不比较；读取失败单独成态。
        let points = (1...5).map {
            point(year: 2026, month: 11, day: $0, value: 98)
        }
        let rows = PanoramaPhase3.seasonalComparison(
            categories: [category("血氧", points: points),
                         category("腕温", points: [], readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(rows[0].currentDays, 5)
        XCTAssertTrue(rows[0].line.contains("两段各满 14 天才比较"))
        XCTAssertTrue(rows[0].line.contains("没记录不等于没发生"))
        XCTAssertTrue(rows[1].line.contains("读取失败"))
        XCTAssertTrue(rows[1].line.contains("不等于没有记录"))
    }

    func testSeasonalExcludesTodayAndFuture() {
        // 本季 14 天恒 60 + 今天/未来极端值不进窗；上季 14 天恒 60：0% 平稳。
        var points: [TrendPoint] = []
        for day in 1...14 {
            points.append(point(year: 2026, month: 10, day: day, value: 60))
            points.append(point(year: 2026, month: 7, day: day, value: 60))
        }
        points.append(point(daysAgo: 0, value: 200))
        points.append(point(daysAgo: -3, value: 200))
        let rows = PanoramaPhase3.seasonalComparison(
            categories: [category("静息心率", points: points)],
            now: now, calendar: calendar)
        XCTAssertEqual(rows[0].currentDays, 14)
        XCTAssertTrue(rows[0].line.contains("0%"))
        XCTAssertTrue(rows[0].line.contains("基本平稳"))
    }
}
