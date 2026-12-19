import XCTest
@testable import HealthCore

final class TodayDeepeningPhase8Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）；
    /// 6 个完整月为 6–11 月，本月至今为 12 月。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(month: Int, day: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 12))!, value: value)
    }

    // MARK: - 步数月历

    func testStepsMonthlyCalendarComparison() {
        // 此前 3 月（6–8 月）每月 5/10 日 6000、20/25 日 8000
        // （月中位 7000，上半月 6000、下半月 8000）；
        // 近 3 月（9–11 月）每月 5/10 日 8000、20/25 日 10000
        // （月中位 9000）；本月 5 日 9000、10 日 11000（中位
        // 10000，只有上半月）。合并中位此前 7000、近 9000，
        // 高约 2000 步。
        var points: [TrendPoint] = []
        for month in 6...11 {
            let recent = month >= 9
            points.append(point(month: month, day: 5, recent ? 8000 : 6000))
            points.append(point(month: month, day: 10, recent ? 8000 : 6000))
            points.append(point(month: month, day: 20, recent ? 10000 : 8000))
            points.append(point(month: month, day: 25, recent ? 10000 : 8000))
        }
        points.append(point(month: 12, day: 5, 9000))
        points.append(point(month: 12, day: 10, 11000))
        points.append(point(month: 12, day: 18, 99999)) // 今天不进
        points.append(point(month: 12, day: 19, 99999)) // 未来排除
        points.append(point(month: 5, day: 31, 5000)) // 窗口外
        let result = TodayDeepeningPhase8.stepsMonthlyCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [4, 4, 4, 4, 4, 4, 2])
        XCTAssertEqual(result.months.map(\.medianDailySteps),
                       [7000, 7000, 7000, 9000, 9000, 9000, 10000])
        XCTAssertEqual(result.months[5].firstHalfMedianSteps, 8000)
        XCTAssertEqual(result.months[5].secondHalfMedianSteps, 10000)
        XCTAssertNil(result.months[6].secondHalfMedianSteps)
        XCTAssertEqual(result.months[6].label, "本月至今（2026年12月）")
        XCTAssertEqual(result.recentMedianSteps, 9000)
        XCTAssertEqual(result.priorMedianSteps, 7000)
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months[5].lineText
            .contains("2026年11月：有记录 4 天 · 日中位数 9000 步（上半月 8000、下半月 10000）"))
        XCTAssertTrue(result.summaryLine
            .contains("近 3 个完整月日中位数 9000 步，此前 3 个完整月 7000 步，高约 2000 步"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("1 天在 7 个月窗口外"))
        XCTAssertTrue(result.summaryLine.contains("今天未过完，1 条记录未计入"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testStepsMonthlyCalendarBoundariesAndEmpty() {
        // 5/31 窗口外、6/1 首月上半月（同日两点取最大值
        // 6000）、11/30 末完整月下半月、12/1 本月；
        // 各满 12 天才对照，目前不够。
        let sparse = TodayDeepeningPhase8.stepsMonthlyCalendar(
            points: [point(month: 5, day: 31, 5000),
                     point(month: 6, day: 1, 1000),
                     point(month: 6, day: 1, 6000),
                     point(month: 11, day: 30, 7000),
                     point(month: 12, day: 1, 8000)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.months.map(\.recordedDays),
                       [1, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(sparse.months[0].medianDailySteps, 6000)
        XCTAssertEqual(sparse.months[5].secondHalfMedianSteps, 7000)
        XCTAssertNil(sparse.months[5].firstHalfMedianSteps)
        XCTAssertNil(sparse.recentMedianSteps)
        XCTAssertTrue(sparse.months[1].lineText.contains("没有步数记录"))
        XCTAssertTrue(sparse.summaryLine
            .contains("各满 12 天记录才对照，目前还不够"))

        let empty = TodayDeepeningPhase8.stepsMonthlyCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.monthsWithData, 0)
        XCTAssertTrue(empty.summaryLine
            .contains("最近 7 个月没有可读取的完整日步数记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }

    // MARK: - 能量月历

    func testEnergyMonthlyCalendarComparison() {
        // 此前 3 月每月 5/10 日 300、20/25 日 400（月中位
        // 350）；近 3 月每月 5/10 日 400、20/25 日 500（月
        // 中位 450）；本月 5 日 500、10 日 600（中位 550）。
        // 合并中位 350→450，高约 29%（100/350≈28.6%）。
        var points: [TrendPoint] = []
        for month in 6...11 {
            let recent = month >= 9
            points.append(point(month: month, day: 5, recent ? 400 : 300))
            points.append(point(month: month, day: 10, recent ? 400 : 300))
            points.append(point(month: month, day: 20, recent ? 500 : 400))
            points.append(point(month: month, day: 25, recent ? 500 : 400))
        }
        points.append(point(month: 12, day: 5, 500))
        points.append(point(month: 12, day: 10, 600))
        let result = TodayDeepeningPhase8.energyMonthlyCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.medianDailyKcal),
                       [350, 350, 350, 450, 450, 450, 550])
        XCTAssertEqual(result.months[0].firstHalfMedianKcal, 300)
        XCTAssertEqual(result.months[0].secondHalfMedianKcal, 400)
        XCTAssertEqual(result.recentMedianKcal, 450)
        XCTAssertEqual(result.priorMedianKcal, 350)
        XCTAssertTrue(result.months[6].lineText
            .contains("本月至今（2026年12月）：有记录 2 天 · 日中位数 550 千卡"))
        XCTAssertTrue(result.summaryLine
            .contains("近 3 个完整月日中位数 450 千卡，此前 3 个完整月 350 千卡，高约 29%"))
        XCTAssertTrue(result.summaryLine.contains("不与整月比"))
    }

    func testEnergyMonthlyCalendarInsufficientAndEmpty() {
        let sparse = TodayDeepeningPhase8.energyMonthlyCalendar(
            points: [point(month: 12, day: 5, 500)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.months.map(\.recordedDays),
                       [0, 0, 0, 0, 0, 0, 1])
        XCTAssertNil(sparse.recentMedianKcal)
        XCTAssertTrue(sparse.months[0].lineText.contains("没有活动能量记录"))
        XCTAssertTrue(sparse.summaryLine
            .contains("各满 12 天记录才对照，目前还不够"))

        let empty = TodayDeepeningPhase8.energyMonthlyCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.monthsWithData, 0)
        XCTAssertTrue(empty.summaryLine
            .contains("最近 7 个月没有可读取的完整日活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
