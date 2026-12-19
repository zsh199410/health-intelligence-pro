import XCTest
@testable import HealthCore

final class HeartDeepeningPhase7Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，本周自周一 12/14 起，
    /// 8 个完整周自 10/19 起）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(month: Int, day: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: 2026, month: month, day: day,
                                 hour: 8))!, value: value)
    }

    /// 8 个完整周每周周一（工作日）+ 周六（周末）各一天，
    /// 此前 4 周取 prior 值、近 4 周取 recent 值。
    private func weeklyPoints(priorWeekday: Double, priorWeekend: Double,
                              recentWeekday: Double, recentWeekend: Double)
        -> [TrendPoint] {
        let mondays = [(10, 19), (10, 26), (11, 2), (11, 9),
                       (11, 16), (11, 23), (11, 30), (12, 7)]
        let saturdays = [(10, 24), (10, 31), (11, 7), (11, 14),
                         (11, 21), (11, 28), (12, 5), (12, 12)]
        var points: [TrendPoint] = []
        for index in 0..<8 {
            let weekdayValue = index < 4 ? priorWeekday : recentWeekday
            let weekendValue = index < 4 ? priorWeekend : recentWeekend
            points.append(point(month: mondays[index].0,
                                day: mondays[index].1, weekdayValue))
            points.append(point(month: saturdays[index].0,
                                day: saturdays[index].1, weekendValue))
        }
        return points
    }

    // MARK: - 心率周历

    func testHeartRateWeeklySplitCalendar() {
        // 此前 4 周工作日 70 / 周末 74（周中位 72、合并中位 72），
        // 近 4 周工作日 76 / 周末 80（周中位 78、合并中位 78），高约 6
        var points = weeklyPoints(priorWeekday: 70, priorWeekend: 74,
                                  recentWeekday: 76, recentWeekend: 80)
        points += [point(month: 12, day: 14, 78),   // 本周周一
                   point(month: 12, day: 17, 80),   // 本周周四（昨日）
                   point(month: 12, day: 18, 99),   // 今天未过完排除
                   point(month: 12, day: 19, 99),   // 未来排除
                   point(month: 10, day: 18, 60)]   // 9 周窗口外
        let result = HeartRateWeeklySplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.recordedDays),
                       [2, 2, 2, 2, 2, 2, 2, 2, 2])
        XCTAssertEqual(result.weeks.map(\.medianDaily),
                       [72, 72, 72, 72, 78, 78, 78, 78, 79])
        XCTAssertEqual(result.weeks[7].weekdayMedianDaily, 76)
        XCTAssertEqual(result.weeks[7].weekendMedianDaily, 80)
        XCTAssertEqual(result.weeks[8].label, "本周至今")
        XCTAssertNil(result.weeks[8].weekendMedianDaily)
        XCTAssertEqual(result.weeksWithData, 9)
        XCTAssertEqual(result.recentMedianDaily, 78)
        XCTAssertEqual(result.priorMedianDaily, 72)
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.weeks[7].lineText.contains("12月7日那周"))
        XCTAssertTrue(result.weeks[7].lineText.contains("工作日 76、周末 80"))
        XCTAssertTrue(result.summaryLine.contains("高约 6 次/分"))
        XCTAssertTrue(result.summaryLine.contains("不与整周比"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("1 天在 9 周窗口外"))
    }

    // MARK: - 血氧周历

    func testOxygenWeeklySplitCalendar() {
        // 此前 4 周工作日 96 / 周末 97（周中位 96.5、最低 96），
        // 近 4 周工作日 98 / 周末 99（周中位 98.5、最低 98），高约 2.0
        var points = weeklyPoints(priorWeekday: 96, priorWeekend: 97,
                                  recentWeekday: 98, recentWeekend: 99)
        points += [point(month: 12, day: 14, 98),
                   point(month: 12, day: 17, 99)]
        let result = OxygenWeeklySplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.recordedDays),
                       [2, 2, 2, 2, 2, 2, 2, 2, 2])
        XCTAssertEqual(result.weeks[0].medianDaily, 96.5)
        XCTAssertEqual(result.weeks[0].minDaily, 96)
        XCTAssertEqual(result.weeks[7].medianDaily, 98.5)
        XCTAssertEqual(result.weeks[7].minDaily, 98)
        XCTAssertEqual(result.weeks[8].medianDaily, 98.5)
        XCTAssertEqual(result.recentMedianDaily, 98.5)
        XCTAssertEqual(result.priorMedianDaily, 96.5)
        XCTAssertTrue(result.weeks[7].lineText.contains("最低日均 98.0%"))
        XCTAssertTrue(result.weeks[7].lineText.contains("工作日 98.0%、周末 99.0%"))
        XCTAssertTrue(result.summaryLine.contains("高约 2.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是夜间最低值"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
    }

    // MARK: - 边界与空态

    func testWeekBoundariesAndInsufficient() {
        // 10/18 窗口外、10/19 首周、12/13 周日属 12/7 那周、
        // 12/14 本周；各段不足 8 天不对照
        let points = [point(month: 10, day: 18, 70),
                      point(month: 10, day: 19, 70),
                      point(month: 12, day: 13, 72),
                      point(month: 12, day: 14, 74)]
        let result = HeartRateWeeklySplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.recordedDays),
                       [1, 0, 0, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(result.weeks[7].weekendMedianDaily, 72)
        XCTAssertNil(result.weeks[7].weekdayMedianDaily)
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertNil(result.recentMedianDaily)
        XCTAssertNil(result.priorMedianDaily)
        XCTAssertTrue(result.summaryLine.contains("各满 8 天记录才对照"))
        XCTAssertTrue(result.weeks[1].lineText.contains("没有记录"))
    }

    func testEmpty() {
        let heartRate = HeartRateWeeklySplitCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(heartRate.weeksWithData, 0)
        XCTAssertTrue(heartRate.weeks.allSatisfy {
            $0.lineText.contains("没有记录")
        })
        XCTAssertTrue(heartRate.summaryLine.contains("不代表心率正常"))
        let oxygen = OxygenWeeklySplitCalendar.summarize(
            points: [point(month: 12, day: 18, 98)],
            now: now, calendar: calendar)
        XCTAssertEqual(oxygen.weeksWithData, 0)
        XCTAssertEqual(oxygen.todayExcluded, 1)
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
        XCTAssertTrue(oxygen.summaryLine.contains("今天未过完"))
    }
}
