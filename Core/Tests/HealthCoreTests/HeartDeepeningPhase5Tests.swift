import XCTest
@testable import HealthCore

final class HeartDeepeningPhase5Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五），本周自 12 月 14 日起。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(_ year: Int, _ month: Int, _ day: Int,
                       _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: year, month: month, day: day,
                                 hour: 12))!, value: value)
    }

    private func point(daysAgo: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(byAdding: .day, value: -daysAgo,
                                             to: now)!, value: value)
    }

    // MARK: - 心率季节趋势

    func testSeasonalTrend() {
        // 2025冬 7 天 70、2026秋 7 天 76、本季 7 天 71，未来 1 条
        var points: [TrendPoint] = []
        for day in 1...7 { points.append(point(2025, 12, day, 70)) }
        for day in 1...7 { points.append(point(2026, 9, day, 76)) }
        for day in 11...17 { points.append(point(2026, 12, day, 71)) }
        points.append(point(daysAgo: -1, 99))
        let result = HeartRateSeasonalTrend.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.seasons.map(\.recordedDays), [7, 0, 0, 7, 7])
        XCTAssertEqual(result.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.medianDaily, 71)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.seasons[1].lineText.contains("没有记录"))
        XCTAssertTrue(result.summaryLine.contains("与上一季比低约 5 次/分"))
        XCTAssertTrue(result.summaryLine.contains("与去年同季比基本接近"))
        XCTAssertTrue(result.summaryLine.contains("不代表心脏好坏"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testSeasonalInsufficientAndEmpty() {
        var points: [TrendPoint] = []
        for day in 1...7 { points.append(point(2026, 9, day, 76)) }
        for day in 15...17 { points.append(point(2026, 12, day, 71)) }
        let result = HeartRateSeasonalTrend.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertTrue(result.summaryLine.contains("各满 7 天记录才对照"))
        let empty = HeartRateSeasonalTrend.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertTrue(empty.summaryLine.contains("本季还没有"))
        XCTAssertTrue(empty.summaryLine.contains("不代表心率正常"))
    }

    // MARK: - 血氧完整周周历

    func testOxygenCompleteWeeks() {
        // 8 个完整周各 2 天：此前 4 周 96，近 4 周 97/98（周中位数 97.5）
        // 本周 1 天 95；未来 1 条
        var points: [TrendPoint] = []
        for (index, startAgo) in [60, 53, 46, 39].enumerated() {
            _ = index
            points.append(point(daysAgo: startAgo, 96))
            points.append(point(daysAgo: startAgo - 1, 96))
        }
        for startAgo in [32, 25, 18, 11] {
            points.append(point(daysAgo: startAgo, 97))
            points.append(point(daysAgo: startAgo - 1, 98))
        }
        points.append(point(daysAgo: 2, 95))
        points.append(point(daysAgo: -1, 99))
        let result = OxygenCompleteWeekCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.dropLast().map(\.recordedDays),
                       [2, 2, 2, 2, 2, 2, 2, 2])
        XCTAssertEqual(result.weeks.last?.medianDaily, 95)
        XCTAssertEqual(result.weeks.last?.minDaily, 95)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains("高约 1.5 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是夜间最低值"))
        XCTAssertTrue(result.weeks.last?.lineText(calendar: calendar)
            .contains("本周至今") ?? false)
    }

    func testOxygenInsufficientAndEmpty() {
        let result = OxygenCompleteWeekCalendar.summarize(
            points: [point(daysAgo: 11, 97), point(daysAgo: 2, 96)],
            now: now, calendar: calendar)
        XCTAssertTrue(result.summaryLine.contains("各满 8 天才对照"))
        let empty = OxygenCompleteWeekCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertTrue(empty.summaryLine.contains("没有可读取的血氧日均"))
        XCTAssertTrue(empty.summaryLine.contains("不代表血氧正常"))
    }
}
