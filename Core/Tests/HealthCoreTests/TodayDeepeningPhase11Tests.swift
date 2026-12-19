import XCTest
@testable import HealthCore

final class TodayDeepeningPhase11Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，近 90 个
    /// 完整日窗口为 9/19–12/17，今天不进窗口）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(month: Int, day: Int, hour: Int, minute: Int = 0,
                       _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: 2026, month: month, day: day,
                                 hour: hour, minute: minute))!,
                   value: value)
    }

    // MARK: - 步数时段

    func testStepsDaypartCalendar() {
        // 晨 3000/4000/5000（中位 4000，3 天）、午 6000/7000
        // （中位 6500，2 天）、晚 8000/9000/10000（中位 9000，
        // 2 天）、夜 500/700（中位 600，2 天）；零点锚点 2 个
        // 单列排除，窗口外/今天/未来共 3 条排除
        let points = [
            point(month: 12, day: 15, hour: 8, 3000),
            point(month: 12, day: 16, hour: 8, 4000),
            point(month: 12, day: 17, hour: 9, 5000),
            point(month: 12, day: 16, hour: 13, 6000),
            point(month: 12, day: 17, hour: 14, 7000),
            point(month: 12, day: 16, hour: 19, 8000),
            point(month: 12, day: 16, hour: 21, 9000),
            point(month: 12, day: 17, hour: 20, 10000),
            point(month: 12, day: 16, hour: 2, 500),
            point(month: 12, day: 17, hour: 3, 700),
            point(month: 12, day: 16, hour: 0, 9000),  // 日汇总锚点
            point(month: 12, day: 17, hour: 0, 10000), // 日汇总锚点
            point(month: 9, day: 18, hour: 8, 6000),   // 窗口外
            point(month: 12, day: 18, hour: 8, 2000),  // 今天不进窗口
            point(month: 12, day: 19, hour: 8, 2000),  // 未来排除
        ]
        let result = TodayDeepeningPhase11.stepsDaypartCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.recordedDays), [3, 2, 2, 2])
        XCTAssertEqual(result.dayparts.map(\.pointCount), [3, 2, 3, 2])
        XCTAssertEqual(result.dayparts.map(\.medianValue),
                       [4000, 6500, 9000, 600])
        XCTAssertEqual(result.timestampedPoints, 10)
        XCTAssertEqual(result.dayAnchoredPoints, 2)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.dayparts[0].lineText.contains("晨（6–12时）"))
        XCTAssertTrue(result.dayparts[0].lineText.contains("中位数 4000 步"))
        XCTAssertTrue(result.dayparts[3].lineText.contains("夜（0–6时）"))
        XCTAssertTrue(result.summaryLine.contains("时段间不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("2 个日汇总点"))
        XCTAssertTrue(result.summaryLine.contains("已排除在时段分布外"))
        XCTAssertTrue(result.summaryLine.contains("3 条记录在近 90 个完整日窗口外"))
    }

    // MARK: - 能量时段

    func testEnergyDaypartCalendar() {
        // 晨 100/200（中位 150）、午 300、晚 400/500/600
        // （中位 500）、夜 20/40（中位 30）；零点锚点 1 个、
        // 今天 1 条排除
        let points = [
            point(month: 12, day: 16, hour: 8, 100),
            point(month: 12, day: 17, hour: 8, 200),
            point(month: 12, day: 17, hour: 13, 300),
            point(month: 12, day: 15, hour: 20, 400),
            point(month: 12, day: 16, hour: 20, 500),
            point(month: 12, day: 17, hour: 20, 600),
            point(month: 12, day: 16, hour: 2, 20),
            point(month: 12, day: 17, hour: 3, 40),
            point(month: 12, day: 17, hour: 0, 600),  // 日汇总锚点
            point(month: 12, day: 18, hour: 8, 100),  // 今天不进窗口
        ]
        let result = TodayDeepeningPhase11.energyDaypartCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.recordedDays), [2, 1, 3, 2])
        XCTAssertEqual(result.dayparts.map(\.pointCount), [2, 1, 3, 2])
        XCTAssertEqual(result.dayparts.map(\.medianValue),
                       [150, 300, 500, 30])
        XCTAssertEqual(result.timestampedPoints, 8)
        XCTAssertEqual(result.dayAnchoredPoints, 1)
        XCTAssertEqual(result.outsideWindowPoints, 1)
        XCTAssertTrue(result.dayparts[2].lineText.contains("中位数 500 千卡"))
        XCTAssertTrue(result.summaryLine.contains("能量时段"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("1 个日汇总点"))
    }

    // MARK: - 段与窗口边界

    func testDaypartAndWindowBoundaries() {
        // 9/19 窗口首日 6:00 晨、11:59 晨、12:00 午、
        // 18:00 晚、23:59 晚、0:30 夜、5:59 夜；
        // 0:00 为日汇总锚点，9/18 窗口外、12/18 今天排除
        let points = [
            point(month: 9, day: 19, hour: 6, 1000),
            point(month: 12, day: 17, hour: 11, minute: 59, 2000),
            point(month: 12, day: 17, hour: 12, 3000),
            point(month: 12, day: 17, hour: 18, 4000),
            point(month: 12, day: 17, hour: 23, minute: 59, 5000),
            point(month: 12, day: 17, hour: 0, minute: 30, 100),
            point(month: 12, day: 16, hour: 5, minute: 59, 200),
            point(month: 12, day: 17, hour: 0, 8000),  // 日汇总锚点
            point(month: 9, day: 18, hour: 8, 6000),   // 窗口外
            point(month: 12, day: 18, hour: 8, 2000),  // 今天不进窗口
        ]
        let result = TodayDeepeningPhase11.stepsDaypartCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.pointCount), [2, 1, 2, 2])
        XCTAssertEqual(result.dayparts.map(\.medianValue),
                       [1500, 3000, 4500, 150])
        XCTAssertEqual(result.timestampedPoints, 7)
        XCTAssertEqual(result.dayAnchoredPoints, 1)
        XCTAssertEqual(result.outsideWindowPoints, 2)
    }

    // MARK: - 锚点-only 与空态

    func testAnchorOnlyAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点，暂不能判断
        // 时段分布，绝不算夜间活动
        let anchored = [
            point(month: 12, day: 15, hour: 0, 8000),
            point(month: 12, day: 16, hour: 0, 9000),
            point(month: 12, day: 17, hour: 0, 10000),
        ]
        let steps = TodayDeepeningPhase11.stepsDaypartCalendar(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(steps.timestampedPoints, 0)
        XCTAssertEqual(steps.dayAnchoredPoints, 3)
        XCTAssertEqual(steps.dayparts.map(\.medianValue),
                       [nil, nil, nil, nil])
        XCTAssertTrue(steps.dayparts[3].lineText.contains("不算夜间活动"))
        XCTAssertTrue(steps.summaryLine.contains("暂不能判断时段分布"))
        XCTAssertTrue(steps.summaryLine.contains("更不等于夜间活动的"))
        XCTAssertTrue(steps.summaryLine.contains("3 个日汇总点"))

        let empty = TodayDeepeningPhase11.energyDaypartCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.timestampedPoints, 0)
        XCTAssertEqual(empty.dayAnchoredPoints, 0)
        XCTAssertEqual(empty.outsideWindowPoints, 0)
        XCTAssertEqual(empty.dayparts.map(\.medianValue),
                       [nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("暂无带时刻的活动能量记录点"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
