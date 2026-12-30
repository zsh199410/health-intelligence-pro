import XCTest
@testable import HealthCore

final class TodayDeepeningPhase7Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）；
    /// 本周自周一 12/14 起，8 个完整周自 10/19 起。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(month: Int, day: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 12))!, value: value)
    }

    /// 8 个完整周的周一与周六：10/19、10/26、11/2、11/9、
    /// 11/16、11/23、11/30、12/7（周一）与对应周六。
    private let mondays: [(Int, Int)] = [(10, 19), (10, 26), (11, 2),
                                         (11, 9), (11, 16), (11, 23),
                                         (11, 30), (12, 7)]
    private let saturdays: [(Int, Int)] = [(10, 24), (10, 31), (11, 7),
                                           (11, 14), (11, 21), (11, 28),
                                           (12, 5), (12, 12)]

    // MARK: - 步数周历

    func testStepsWeeklyCalendarComparison() {
        // 此前 4 周每周周一 6000、周六 8000（周中位 7000）；
        // 近 4 周每周周一 8000、周六 10000（周中位 9000）；
        // 本周周一 9000、周三 11000（中位 10000，无周末）。
        // 合并中位此前 7000、近 9000，高约 2000 步。
        var points: [TrendPoint] = []
        for index in 0..<8 {
            let recent = index >= 4
            points.append(point(month: mondays[index].0,
                                day: mondays[index].1,
                                recent ? 8000 : 6000))
            points.append(point(month: saturdays[index].0,
                                day: saturdays[index].1,
                                recent ? 10000 : 8000))
        }
        points.append(point(month: 12, day: 14, 9000))
        points.append(point(month: 12, day: 16, 11000))
        points.append(point(month: 12, day: 18, 99999)) // 今天不进
        points.append(point(month: 12, day: 19, 99999)) // 未来排除
        points.append(point(month: 10, day: 18, 5000)) // 窗口外
        let result = TodayDeepeningPhase7.stepsWeeklyCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.recordedDays),
                       [2, 2, 2, 2, 2, 2, 2, 2, 2])
        XCTAssertEqual(result.weeks.map(\.medianDailySteps),
                       [7000, 7000, 7000, 7000,
                        9000, 9000, 9000, 9000, 10000])
        XCTAssertEqual(result.weeks[7].weekdayMedianSteps, 8000)
        XCTAssertEqual(result.weeks[7].weekendMedianSteps, 10000)
        XCTAssertNil(result.weeks[8].weekendMedianSteps)
        XCTAssertEqual(result.weeks[8].label, "本周至今")
        XCTAssertEqual(result.recentMedianSteps, 9000)
        XCTAssertEqual(result.priorMedianSteps, 7000)
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.weeks[7].lineText
            .contains("12月7日那周：有记录 2 天 · 日中位数 9000 步（工作日 8000、周末 10000）"))
        XCTAssertTrue(result.summaryLine
            .contains("近 4 个完整周日中位数 9000 步，此前 4 个完整周 7000 步，高约 2000 步"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("1 天在 9 周窗口外"))
        XCTAssertTrue(result.summaryLine.contains("今天未过完，1 条记录未计入"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testStepsWeeklyCalendarBoundariesAndEmpty() {
        // 10/18 窗口外、10/19 首周、12/13 周日末完整周、
        // 12/14 本周；各满 8 天才对照，目前不够。
        let sparse = TodayDeepeningPhase7.stepsWeeklyCalendar(
            points: [point(month: 10, day: 18, 5000),
                     point(month: 10, day: 19, 6000),
                     point(month: 12, day: 13, 7000),
                     point(month: 12, day: 14, 8000)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.weeks.map(\.recordedDays),
                       [1, 0, 0, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(sparse.weeks[7].weekendMedianSteps, 7000)
        XCTAssertNil(sparse.recentMedianSteps)
        XCTAssertTrue(sparse.weeks[1].lineText.contains("没有步数记录"))
        XCTAssertTrue(sparse.summaryLine
            .contains("各满 8 天记录才对照，目前还不够"))

        let empty = TodayDeepeningPhase7.stepsWeeklyCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.weeksWithData, 0)
        XCTAssertTrue(empty.summaryLine
            .contains("最近 9 周没有可读取的完整日步数记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }

    // MARK: - 能量周历

    func testEnergyWeeklyCalendarComparison() {
        // 此前 4 周每周周一 300、周六 400（周中位 350）；
        // 近 4 周每周周一 400、周六 500（周中位 450）；
        // 本周周一 500、周三 600（中位 550）。
        // 合并中位 350→450，高约 29%（100/350≈28.6%）。
        var points: [TrendPoint] = []
        for index in 0..<8 {
            let recent = index >= 4
            points.append(point(month: mondays[index].0,
                                day: mondays[index].1,
                                recent ? 400 : 300))
            points.append(point(month: saturdays[index].0,
                                day: saturdays[index].1,
                                recent ? 500 : 400))
        }
        points.append(point(month: 12, day: 14, 500))
        points.append(point(month: 12, day: 16, 600))
        let result = TodayDeepeningPhase7.energyWeeklyCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.medianDailyKcal),
                       [350, 350, 350, 350, 450, 450, 450, 450, 550])
        XCTAssertEqual(result.weeks[0].weekdayMedianKcal, 300)
        XCTAssertEqual(result.weeks[0].weekendMedianKcal, 400)
        XCTAssertEqual(result.recentMedianKcal, 450)
        XCTAssertEqual(result.priorMedianKcal, 350)
        XCTAssertTrue(result.weeks[8].lineText
            .contains("本周至今：有记录 2 天 · 日中位数 550 千卡"))
        XCTAssertTrue(result.summaryLine
            .contains("近 4 个完整周日中位数 450 千卡，此前 4 个完整周 350 千卡，高约 29%"))
        XCTAssertTrue(result.summaryLine.contains("不与整周比"))
    }

    func testEnergyWeeklyCalendarInsufficientAndEmpty() {
        let sparse = TodayDeepeningPhase7.energyWeeklyCalendar(
            points: [point(month: 12, day: 14, 500)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.weeks.map(\.recordedDays),
                       [0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertNil(sparse.recentMedianKcal)
        XCTAssertTrue(sparse.weeks[0].lineText.contains("没有活动能量记录"))
        XCTAssertTrue(sparse.summaryLine
            .contains("各满 8 天记录才对照，目前还不够"))

        let empty = TodayDeepeningPhase7.energyWeeklyCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.weeksWithData, 0)
        XCTAssertTrue(empty.summaryLine
            .contains("最近 9 周没有可读取的完整日活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
