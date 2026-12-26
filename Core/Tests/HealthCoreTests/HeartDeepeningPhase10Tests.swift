import XCTest
@testable import HealthCore

final class HeartDeepeningPhase10Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，上一完整自然年
    /// 为 2025 年，本年至今只含截至 12/17 的完整日）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(year: Int = 2026, month: Int, day: Int,
                       _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: year, month: month, day: day,
                                 hour: 8))!, value: value)
    }

    /// 某年每季首月 8 天（2/4/…/16 日），四季分别取给定值。
    private func annualPoints(year: Int,
                              quarterValues: [Double]) -> [TrendPoint] {
        var points: [TrendPoint] = []
        for quarter in 0..<4 {
            for day in stride(from: 2, through: 16, by: 2) {
                points.append(point(year: year, month: quarter * 3 + 1,
                                    day: day, quarterValues[quarter]))
            }
        }
        return points
    }

    // MARK: - 心率年度

    func testHeartRateAnnualSplitCalendar() {
        // 2025 四季 70/72/74/76（年中位 73），2026 四季
        // 78/80/82/84（年中位 81）；本年不与整年比
        var points = annualPoints(year: 2025,
                                  quarterValues: [70, 72, 74, 76])
        points += annualPoints(year: 2026,
                               quarterValues: [78, 80, 82, 84])
        points += [point(month: 12, day: 18, 99),   // 今天未过完排除
                   point(month: 12, day: 19, 99),   // 未来排除
                   point(year: 2024, month: 12, day: 31, 60)] // 窗口外
        let result = HeartRateAnnualSplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.years.map(\.recordedDays), [32, 32])
        XCTAssertEqual(result.years.map(\.medianDaily), [73, 81])
        XCTAssertEqual(result.years[0].quarterMedianDaily,
                       [70, 72, 74, 76])
        XCTAssertEqual(result.years[1].quarterMedianDaily,
                       [78, 80, 82, 84])
        XCTAssertEqual(result.years[0].label, "2025年")
        XCTAssertEqual(result.years[1].label, "本年至今（2026年）")
        XCTAssertEqual(result.yearsWithData, 2)
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.years[0].lineText.contains("第1季度 70"))
        XCTAssertTrue(result.years[0].lineText.contains("第4季度 76"))
        XCTAssertTrue(result.summaryLine.contains("不与整年比"))
        XCTAssertTrue(result.summaryLine.contains("两年不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("1 天在窗口外"))
    }

    // MARK: - 血氧年度

    func testOxygenAnnualSplitCalendar() {
        // 2025 四季 96/96.5/97/97.5（年中位 96.75、最低 96），
        // 2026 四季 98/98.5/99/99.5（年中位 98.75、最低 98）
        var points = annualPoints(year: 2025,
                                  quarterValues: [96, 96.5, 97, 97.5])
        points += annualPoints(year: 2026,
                               quarterValues: [98, 98.5, 99, 99.5])
        let result = OxygenAnnualSplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.years.map(\.recordedDays), [32, 32])
        XCTAssertEqual(result.years[0].medianDaily, 96.75)
        XCTAssertEqual(result.years[0].minDaily, 96)
        XCTAssertEqual(result.years[1].medianDaily, 98.75)
        XCTAssertEqual(result.years[1].minDaily, 98)
        XCTAssertEqual(result.years[1].quarterMedianDaily,
                       [98, 98.5, 99, 99.5])
        XCTAssertTrue(result.years[0].lineText.contains("最低日均 96.0%"))
        XCTAssertTrue(result.years[1].lineText.contains("第4季度 99.5%"))
        XCTAssertTrue(result.summaryLine.contains("不是夜间最低值"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
    }

    // MARK: - 边界与空态

    func testYearBoundaries() {
        // 2024/12/31 窗口外、2025/1/1 上一年第 1 季度、
        // 2025/12/31 上一年第 4 季度、2026/1/1 本年第 1 季度
        let points = [point(year: 2024, month: 12, day: 31, 70),
                      point(year: 2025, month: 1, day: 1, 70),
                      point(year: 2025, month: 12, day: 31, 72),
                      point(month: 1, day: 1, 74)]
        let result = HeartRateAnnualSplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.years.map(\.recordedDays), [2, 1])
        XCTAssertEqual(result.years[0].quarterMedianDaily,
                       [70, nil, nil, 72])
        XCTAssertEqual(result.years[1].quarterMedianDaily,
                       [74, nil, nil, nil])
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertTrue(result.years[0].lineText.contains("第1季度 70、第4季度 72"))
    }

    func testEmpty() {
        let heartRate = HeartRateAnnualSplitCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(heartRate.yearsWithData, 0)
        XCTAssertTrue(heartRate.years.allSatisfy {
            $0.lineText.contains("没有记录")
        })
        XCTAssertTrue(heartRate.summaryLine.contains("不代表心率正常"))
        let oxygen = OxygenAnnualSplitCalendar.summarize(
            points: [point(month: 12, day: 18, 98)],
            now: now, calendar: calendar)
        XCTAssertEqual(oxygen.yearsWithData, 0)
        XCTAssertEqual(oxygen.todayExcluded, 1)
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
        XCTAssertTrue(oxygen.summaryLine.contains("今天未过完"))
    }
}
