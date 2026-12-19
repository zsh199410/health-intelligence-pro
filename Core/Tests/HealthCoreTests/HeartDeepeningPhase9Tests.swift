import XCTest
@testable import HealthCore

final class HeartDeepeningPhase9Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，3 个完整季度为
    /// 2026 年第 1–3 季度，本季度至今为第 4 季度只含截至 12/17）。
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

    /// 3 个完整季度每月 8 天（2/4/…/16 日），每季三月取
    /// base/base+step/base+2step；第 1、2 季用 prior，第 3 季用 recent。
    private func quarterlyPoints(priorBase: Double, recentBase: Double,
                                 step: Double) -> [TrendPoint] {
        var points: [TrendPoint] = []
        for month in 1...9 {
            let base = month <= 6 ? priorBase : recentBase
            let value = base + Double((month - 1) % 3) * step
            for day in stride(from: 2, through: 16, by: 2) {
                points.append(point(month: month, day: day, value))
            }
        }
        return points
    }

    // MARK: - 心率季度

    func testHeartRateQuarterlySplitCalendar() {
        // 第 1、2 季三月 70/72/74（季中位 72），第 3 季 76/78/80
        // （季中位 78），最近季比上季高约 6 次/分
        var points = quarterlyPoints(priorBase: 70, recentBase: 76, step: 2)
        points += [point(month: 12, day: 2, 78),    // 本季度
                   point(month: 12, day: 17, 80),   // 本季度（昨日）
                   point(month: 12, day: 18, 99),   // 今天未过完排除
                   point(month: 12, day: 19, 99),   // 未来排除
                   point(year: 2025, month: 12, day: 31, 60)] // 窗口外
        let result = HeartRateQuarterlySplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.recordedDays),
                       [24, 24, 24, 2])
        XCTAssertEqual(result.quarters.map(\.medianDaily),
                       [72, 72, 78, 79])
        XCTAssertEqual(result.quarters[2].monthMedianDaily, [76, 78, 80])
        XCTAssertEqual(result.quarters[3].label, "本季度至今（2026年第4季度）")
        XCTAssertEqual(result.quartersWithData, 4)
        XCTAssertEqual(result.recentMedianDaily, 78)
        XCTAssertEqual(result.priorMedianDaily, 72)
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.quarters[2].lineText.contains("2026年第3季度"))
        XCTAssertTrue(result.quarters[2].lineText.contains("首月 76、次月 78、末月 80"))
        XCTAssertTrue(result.summaryLine.contains("高约 6 次/分"))
        XCTAssertTrue(result.summaryLine.contains("不与整季比"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("1 天在窗口外"))
    }

    // MARK: - 血氧季度

    func testOxygenQuarterlySplitCalendar() {
        // 第 1、2 季三月 96/96.5/97（季中位 96.5、最低 96），
        // 第 3 季 98/98.5/99（季中位 98.5、最低 98），高约 2.0
        var points = quarterlyPoints(priorBase: 96, recentBase: 98, step: 0.5)
        points += [point(month: 12, day: 2, 98),
                   point(month: 12, day: 17, 99)]
        let result = OxygenQuarterlySplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.recordedDays),
                       [24, 24, 24, 2])
        XCTAssertEqual(result.quarters[0].medianDaily, 96.5)
        XCTAssertEqual(result.quarters[0].minDaily, 96)
        XCTAssertEqual(result.quarters[2].medianDaily, 98.5)
        XCTAssertEqual(result.quarters[2].minDaily, 98)
        XCTAssertEqual(result.quarters[3].medianDaily, 98.5)
        XCTAssertEqual(result.recentMedianDaily, 98.5)
        XCTAssertEqual(result.priorMedianDaily, 96.5)
        XCTAssertTrue(result.quarters[2].lineText.contains("最低日均 98.0%"))
        XCTAssertTrue(result.quarters[2].lineText.contains("首月 98.0%、次月 98.5%、末月 99.0%"))
        XCTAssertTrue(result.summaryLine.contains("高约 2.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是夜间最低值"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
    }

    // MARK: - 边界与空态

    func testQuarterBoundariesAndInsufficient() {
        // 2025/12/31 窗口外、2026/1/1 首季首月、9/30 末完整季末月、
        // 10/1 本季首月；各季不足 20 天不对照
        let points = [point(year: 2025, month: 12, day: 31, 70),
                      point(month: 1, day: 1, 70),
                      point(month: 9, day: 30, 72),
                      point(month: 10, day: 1, 74)]
        let result = HeartRateQuarterlySplitCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.recordedDays), [1, 0, 1, 1])
        XCTAssertEqual(result.quarters[0].monthMedianDaily, [70, nil, nil])
        XCTAssertEqual(result.quarters[2].monthMedianDaily, [nil, nil, 72])
        XCTAssertEqual(result.quarters[3].monthMedianDaily, [74, nil, nil])
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertNil(result.recentMedianDaily)
        XCTAssertNil(result.priorMedianDaily)
        XCTAssertTrue(result.summaryLine.contains("各满 20 天记录才对照"))
        XCTAssertTrue(result.quarters[1].lineText.contains("没有记录"))
    }

    func testEmpty() {
        let heartRate = HeartRateQuarterlySplitCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(heartRate.quartersWithData, 0)
        XCTAssertTrue(heartRate.quarters.allSatisfy {
            $0.lineText.contains("没有记录")
        })
        XCTAssertTrue(heartRate.summaryLine.contains("不代表心率正常"))
        let oxygen = OxygenQuarterlySplitCalendar.summarize(
            points: [point(month: 12, day: 18, 98)],
            now: now, calendar: calendar)
        XCTAssertEqual(oxygen.quartersWithData, 0)
        XCTAssertEqual(oxygen.todayExcluded, 1)
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
        XCTAssertTrue(oxygen.summaryLine.contains("今天未过完"))
    }
}
