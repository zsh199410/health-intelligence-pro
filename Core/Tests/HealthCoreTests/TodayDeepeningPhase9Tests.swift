import XCTest
@testable import HealthCore

final class TodayDeepeningPhase9Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）；
    /// 3 个完整季度为 2026 年第 1–3 季度，本季度为第 4 季度。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(year: Int = 2026, month: Int, day: Int,
                       _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12))!, value: value)
    }

    /// 每月 8 天：2/5/8/11 日低值、17/20/23/26 日高值，
    /// 月中位为低高均值；整季 24 天。
    private func monthPoints(month: Int, low: Double,
                             high: Double) -> [TrendPoint] {
        [2, 5, 8, 11].map { point(month: month, day: $0, low) }
            + [17, 20, 23, 26].map { point(month: month, day: $0, high) }
    }

    // MARK: - 步数季度

    func testStepsQuarterlyCalendarComparison() {
        // 第 1、2 季度每月 6000/8000（季中位 7000）；
        // 第 3 季度 7、8 月 8000/10000（月中位 9000），
        // 9 月 9000/11000（月中位 10000），季值 8000×8、
        // 9000×4、10000×8、11000×4，中位 (9000+10000)/2
        // =9500；本季度 10/5 9000、11/10 11000，中位 10000。
        // 最近季 vs 上季 7000→9500，高约 2500 步。
        var points: [TrendPoint] = []
        for month in 1...6 {
            points += monthPoints(month: month, low: 6000, high: 8000)
        }
        points += monthPoints(month: 7, low: 8000, high: 10000)
        points += monthPoints(month: 8, low: 8000, high: 10000)
        points += monthPoints(month: 9, low: 9000, high: 11000)
        points.append(point(month: 10, day: 5, 9000))
        points.append(point(month: 11, day: 10, 11000))
        points.append(point(month: 12, day: 18, 99999)) // 今天不进
        points.append(point(month: 12, day: 19, 99999)) // 未来排除
        points.append(point(year: 2025, month: 12, day: 31, 5000)) // 窗口外
        let result = TodayDeepeningPhase9.stepsQuarterlyCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.recordedDays),
                       [24, 24, 24, 2])
        XCTAssertEqual(result.quarters.map(\.medianDailySteps),
                       [7000, 7000, 9500, 10000])
        XCTAssertEqual(result.quarters[2].monthMedianSteps,
                       [9000, 9000, 10000])
        XCTAssertEqual(result.quarters[3].monthMedianSteps,
                       [9000, 11000, nil])
        XCTAssertEqual(result.quarters[3].label,
                       "本季度至今（2026年第4季度）")
        XCTAssertEqual(result.recentMedianSteps, 9500)
        XCTAssertEqual(result.priorMedianSteps, 7000)
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.quarters[2].lineText
            .contains("2026年第3季度：有记录 24 天 · 日中位数 9500 步（首月 9000、次月 9000、末月 10000）"))
        XCTAssertTrue(result.summaryLine
            .contains("最近一个完整季度日中位数 9500 步，上一个完整季度 7000 步，高约 2500 步"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("1 天在窗口外"))
        XCTAssertTrue(result.summaryLine.contains("今天未过完，1 条记录未计入"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testStepsQuarterlyCalendarBoundariesAndEmpty() {
        // 2025/12/31 窗口外、2026/1/1 首季首月（同日两点取
        // 最大值 6000）、9/30 末完整季末月、10/1 本季首月；
        // 各满 20 天才对照，目前不够。
        let sparse = TodayDeepeningPhase9.stepsQuarterlyCalendar(
            points: [point(year: 2025, month: 12, day: 31, 5000),
                     point(month: 1, day: 1, 1000),
                     point(month: 1, day: 1, 6000),
                     point(month: 9, day: 30, 7000),
                     point(month: 10, day: 1, 8000)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.quarters.map(\.recordedDays),
                       [1, 0, 1, 1])
        XCTAssertEqual(sparse.quarters[0].medianDailySteps, 6000)
        XCTAssertEqual(sparse.quarters[0].monthMedianSteps,
                       [6000, nil, nil])
        XCTAssertEqual(sparse.quarters[2].monthMedianSteps,
                       [nil, nil, 7000])
        XCTAssertNil(sparse.recentMedianSteps)
        XCTAssertTrue(sparse.quarters[1].lineText.contains("没有步数记录"))
        XCTAssertTrue(sparse.summaryLine
            .contains("各满 20 天记录才对照，目前还不够"))

        let empty = TodayDeepeningPhase9.stepsQuarterlyCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.quartersWithData, 0)
        XCTAssertTrue(empty.summaryLine
            .contains("最近 4 个季度没有可读取的完整日步数记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }

    // MARK: - 能量季度

    func testEnergyQuarterlyCalendarComparison() {
        // 第 1、2 季度每月 300/400（季中位 350）；第 3 季度
        // 7、8 月 400/500（月中位 450），9 月 500/600（月
        // 中位 550），季值 400×8、500×12、600×4，中位 500；
        // 本季度 10/5 500、11/10 600，中位 550。
        // 最近季 vs 上季 350→500，高约 43%（150/350≈42.9%）。
        var points: [TrendPoint] = []
        for month in 1...6 {
            points += monthPoints(month: month, low: 300, high: 400)
        }
        points += monthPoints(month: 7, low: 400, high: 500)
        points += monthPoints(month: 8, low: 400, high: 500)
        points += monthPoints(month: 9, low: 500, high: 600)
        points.append(point(month: 10, day: 5, 500))
        points.append(point(month: 11, day: 10, 600))
        let result = TodayDeepeningPhase9.energyQuarterlyCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.recordedDays),
                       [24, 24, 24, 2])
        XCTAssertEqual(result.quarters.map(\.medianDailyKcal),
                       [350, 350, 500, 550])
        XCTAssertEqual(result.quarters[2].monthMedianKcal,
                       [450, 450, 550])
        XCTAssertEqual(result.recentMedianKcal, 500)
        XCTAssertEqual(result.priorMedianKcal, 350)
        XCTAssertTrue(result.quarters[3].lineText
            .contains("本季度至今（2026年第4季度）：有记录 2 天 · 日中位数 550 千卡"))
        XCTAssertTrue(result.summaryLine
            .contains("最近一个完整季度日中位数 500 千卡，上一个完整季度 350 千卡，高约 43%"))
        XCTAssertTrue(result.summaryLine.contains("不与整季比"))
    }

    func testEnergyQuarterlyCalendarInsufficientAndEmpty() {
        let sparse = TodayDeepeningPhase9.energyQuarterlyCalendar(
            points: [point(month: 10, day: 5, 500)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.quarters.map(\.recordedDays),
                       [0, 0, 0, 1])
        XCTAssertNil(sparse.recentMedianKcal)
        XCTAssertTrue(sparse.quarters[0].lineText.contains("没有活动能量记录"))
        XCTAssertTrue(sparse.summaryLine
            .contains("各满 20 天记录才对照，目前还不够"))

        let empty = TodayDeepeningPhase9.energyQuarterlyCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.quartersWithData, 0)
        XCTAssertTrue(empty.summaryLine
            .contains("最近 4 个季度没有可读取的完整日活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
