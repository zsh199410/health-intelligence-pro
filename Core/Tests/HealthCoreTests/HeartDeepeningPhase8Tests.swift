import XCTest
@testable import HealthCore

final class HeartDeepeningPhase8Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，6 个完整月为
    /// 6–11 月，本月至今为 12 月只含截至 12/17 的完整日）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(month: Int, day: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: 2026, month: month, day: day,
                                 hour: 8))!, value: value)
    }

    /// 6 个完整月每月上半月 4 天（2/4/6/8 日）+ 下半月 4 天
    /// （17/19/21/23 日），此前 3 月取 prior 值、近 3 月取 recent 值。
    private func monthlyPoints(priorFirst: Double, priorSecond: Double,
                               recentFirst: Double, recentSecond: Double)
        -> [TrendPoint] {
        var points: [TrendPoint] = []
        for month in 6...11 {
            let firstValue = month <= 8 ? priorFirst : recentFirst
            let secondValue = month <= 8 ? priorSecond : recentSecond
            for day in [2, 4, 6, 8] {
                points.append(point(month: month, day: day, firstValue))
            }
            for day in [17, 19, 21, 23] {
                points.append(point(month: month, day: day, secondValue))
            }
        }
        return points
    }

    // MARK: - 心率月历

    func testHeartRateMonthlySplitCalendar() {
        // 此前 3 月上半月 70 / 下半月 74（月中位 72、合并中位 72），
        // 近 3 月上半月 76 / 下半月 80（月中位 78、合并中位 78），高约 6
        var points = monthlyPoints(priorFirst: 70, priorSecond: 74,
                                   recentFirst: 76, recentSecond: 80)
        points += [point(month: 12, day: 2, 78),    // 本月上半月
                   point(month: 12, day: 17, 80),   // 本月下半月（昨日）
                   point(month: 12, day: 18, 99),   // 今天未过完排除
                   point(month: 12, day: 19, 99),   // 未来排除
                   point(month: 5, day: 31, 60)]   // 7 个月窗口外
        let result = HeartRateMonthlySplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [8, 8, 8, 8, 8, 8, 2])
        XCTAssertEqual(result.months.map(\.medianDaily),
                       [72, 72, 72, 78, 78, 78, 79])
        XCTAssertEqual(result.months[5].firstHalfMedianDaily, 76)
        XCTAssertEqual(result.months[5].secondHalfMedianDaily, 80)
        XCTAssertEqual(result.months[6].label, "本月至今（2026年12月）")
        XCTAssertEqual(result.monthsWithData, 7)
        XCTAssertEqual(result.recentMedianDaily, 78)
        XCTAssertEqual(result.priorMedianDaily, 72)
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months[5].lineText.contains("2026年11月"))
        XCTAssertTrue(result.months[5].lineText.contains("上半月 76、下半月 80"))
        XCTAssertTrue(result.summaryLine.contains("高约 6 次/分"))
        XCTAssertTrue(result.summaryLine.contains("不与整月比"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("1 天在 7 个月窗口外"))
    }

    // MARK: - 血氧月历

    func testOxygenMonthlySplitCalendar() {
        // 此前 3 月上半月 96 / 下半月 97（月中位 96.5、最低 96），
        // 近 3 月上半月 98 / 下半月 99（月中位 98.5、最低 98），高约 2.0
        var points = monthlyPoints(priorFirst: 96, priorSecond: 97,
                                   recentFirst: 98, recentSecond: 99)
        points += [point(month: 12, day: 2, 98),
                   point(month: 12, day: 17, 99)]
        let result = OxygenMonthlySplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [8, 8, 8, 8, 8, 8, 2])
        XCTAssertEqual(result.months[0].medianDaily, 96.5)
        XCTAssertEqual(result.months[0].minDaily, 96)
        XCTAssertEqual(result.months[5].medianDaily, 98.5)
        XCTAssertEqual(result.months[5].minDaily, 98)
        XCTAssertEqual(result.months[6].medianDaily, 98.5)
        XCTAssertEqual(result.recentMedianDaily, 98.5)
        XCTAssertEqual(result.priorMedianDaily, 96.5)
        XCTAssertTrue(result.months[5].lineText.contains("最低日均 98.0%"))
        XCTAssertTrue(result.months[5].lineText.contains("上半月 98.0%、下半月 99.0%"))
        XCTAssertTrue(result.summaryLine.contains("高约 2.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是夜间最低值"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
    }

    // MARK: - 边界与空态

    func testMonthBoundariesAndInsufficient() {
        // 5/31 窗口外、6/1 首月上半月、11/30 末完整月下半月、
        // 12/1 本月；各段不足 12 天不对照
        let points = [point(month: 5, day: 31, 70),
                      point(month: 6, day: 1, 70),
                      point(month: 11, day: 30, 72),
                      point(month: 12, day: 1, 74)]
        let result = HeartRateMonthlySplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(result.months[0].firstHalfMedianDaily, 70)
        XCTAssertNil(result.months[0].secondHalfMedianDaily)
        XCTAssertEqual(result.months[5].secondHalfMedianDaily, 72)
        XCTAssertNil(result.months[5].firstHalfMedianDaily)
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertNil(result.recentMedianDaily)
        XCTAssertNil(result.priorMedianDaily)
        XCTAssertTrue(result.summaryLine.contains("各满 12 天记录才对照"))
        XCTAssertTrue(result.months[1].lineText.contains("没有记录"))
    }

    func testEmpty() {
        let heartRate = HeartRateMonthlySplitCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(heartRate.monthsWithData, 0)
        XCTAssertTrue(heartRate.months.allSatisfy {
            $0.lineText.contains("没有记录")
        })
        XCTAssertTrue(heartRate.summaryLine.contains("不代表心率正常"))
        let oxygen = OxygenMonthlySplitCalendar.summarize(
            points: [point(month: 12, day: 18, 98)],
            now: now, calendar: calendar)
        XCTAssertEqual(oxygen.monthsWithData, 0)
        XCTAssertEqual(oxygen.todayExcluded, 1)
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
        XCTAssertTrue(oxygen.summaryLine.contains("今天未过完"))
    }
}
