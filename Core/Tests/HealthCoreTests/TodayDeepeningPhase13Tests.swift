import XCTest
@testable import HealthCore

final class TodayDeepeningPhase13Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，近 90 个
    /// 完整日窗口为 9/19–12/17，周一至周日 13/13/13/13/
    /// 12/13/13 天，今天不进窗口）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(month: Int, day: Int, hour: Int = 0,
                       minute: Int = 0, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: 2026, month: month, day: day,
                                 hour: hour, minute: minute))!,
                   value: value)
    }

    // MARK: - 步数星期几

    func testStepsWeekdayCalendar() {
        // 周一 12/14 同日两条 8000/12000（算一天，中位
        // 10000）、周二 9000、周三 10000、周四 11000、
        // 周五 12/11 10000、周六 6000、周日 7000；
        // 窗口外/今天/未来共 3 条排除
        let points = [
            point(month: 12, day: 14, 8000),
            point(month: 12, day: 14, hour: 20, 12000),
            point(month: 12, day: 15, 9000),
            point(month: 12, day: 16, 10000),
            point(month: 12, day: 17, 11000),
            point(month: 12, day: 11, 10000),
            point(month: 12, day: 12, 6000),
            point(month: 12, day: 13, 7000),
            point(month: 9, day: 18, 6000),   // 窗口外
            point(month: 12, day: 18, hour: 8, 2000),  // 今天不进窗口
            point(month: 12, day: 19, 2000),  // 未来排除
        ]
        let result = TodayDeepeningPhase13.stepsWeekdayCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.days.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.days.map(\.pointCount),
                       [2, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.days.map(\.medianValue),
                       [10000, 9000, 10000, 11000, 10000, 6000, 7000])
        XCTAssertEqual(result.windowPoints, 8)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.days[0].lineText.contains("周一"))
        XCTAssertTrue(result.days[0].lineText.contains("有记录 1/13 天"))
        XCTAssertTrue(result.days[0].lineText.contains("中位数 10000 步"))
        XCTAssertTrue(result.days[4].lineText.contains("有记录 1/12 天"))
        XCTAssertTrue(result.summaryLine.contains("最高周四 11000 步"))
        XCTAssertTrue(result.summaryLine.contains("最低周六 6000 步"))
        XCTAssertTrue(result.summaryLine.contains("相差约 5000 步"))
        XCTAssertTrue(result.summaryLine.contains("节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("3 条记录在近 90 个完整日窗口外"))
    }

    // MARK: - 能量星期几

    func testEnergyWeekdayCalendar() {
        // 周一至周日 400/500/600/550/450/300/350，
        // 最高周三、最低周六；今天 1 条排除
        let points = [
            point(month: 12, day: 14, 400),
            point(month: 12, day: 15, 500),
            point(month: 12, day: 16, 600),
            point(month: 12, day: 17, 550),
            point(month: 12, day: 11, 450),
            point(month: 12, day: 12, 300),
            point(month: 12, day: 13, 350),
            point(month: 12, day: 18, hour: 8, 100),  // 今天不进窗口
        ]
        let result = TodayDeepeningPhase13.energyWeekdayCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.days.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.days.map(\.pointCount),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.days.map(\.medianValue),
                       [400, 500, 600, 550, 450, 300, 350])
        XCTAssertEqual(result.windowPoints, 7)
        XCTAssertEqual(result.outsideWindowPoints, 1)
        XCTAssertTrue(result.days[2].lineText.contains("中位数 600 千卡"))
        XCTAssertTrue(result.summaryLine.contains("能量星期几"))
        XCTAssertTrue(result.summaryLine.contains("最高周三 600 千卡"))
        XCTAssertTrue(result.summaryLine.contains("最低周六 300 千卡"))
        XCTAssertTrue(result.summaryLine.contains("相差约 300 千卡"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
    }

    // MARK: - 星期与窗口边界

    func testWeekdayAndWindowBoundaries() {
        // 9/19 周六窗口首日、12/11 周五 23:59、12/12 周六
        // 0:00 零点锚点按归日计入周六、12/13 周日 23:59、
        // 12/14 周一 0:00 锚点计入周一；9/18 窗口外、
        // 12/18 今天排除；周二至周四缺天点名
        let points = [
            point(month: 9, day: 19, 5000),
            point(month: 12, day: 11, hour: 23, minute: 59, 9000),
            point(month: 12, day: 12, 6000),
            point(month: 12, day: 13, hour: 23, minute: 59, 7000),
            point(month: 12, day: 14, 10000),
            point(month: 9, day: 18, 6000),   // 窗口外
            point(month: 12, day: 18, hour: 8, 2000),  // 今天不进窗口
        ]
        let result = TodayDeepeningPhase13.stepsWeekdayCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.days.map(\.recordedDays),
                       [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(result.days.map(\.pointCount),
                       [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(result.days.map(\.medianValue),
                       [10000, nil, nil, nil, 9000, 5500, 7000])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 2)
        XCTAssertTrue(result.summaryLine.contains("周二、周三、周四暂无记录"))
        XCTAssertTrue(result.days[1].lineText.contains("暂不能判断该星期步数"))
    }

    // MARK: - 锚点-only、单星期与空态

    func testAnchorOnlySingleWeekdayAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点，按归日分星期，
        // 周一至周三 8000/9000/10000，周四至周日缺天点名
        let anchored = [
            point(month: 12, day: 14, 8000),
            point(month: 12, day: 15, 9000),
            point(month: 12, day: 16, 10000),
        ]
        let steps = TodayDeepeningPhase13.stepsWeekdayCalendar(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(steps.windowPoints, 3)
        XCTAssertEqual(steps.days.map(\.medianValue),
                       [8000, 9000, 10000, nil, nil, nil, nil])
        XCTAssertTrue(steps.days[3].lineText.contains("暂不能判断该星期步数"))
        XCTAssertTrue(steps.summaryLine.contains("日汇总点按归日计入"))
        XCTAssertTrue(steps.summaryLine.contains("相差约 2000 步"))
        XCTAssertTrue(steps.summaryLine.contains("周四、周五、周六、周日暂无记录"))

        // 只有一个星期有记录时不报相差
        let single = TodayDeepeningPhase13.stepsWeekdayCalendar(
            points: [point(month: 12, day: 14, 8000)],
            now: now, calendar: calendar)
        XCTAssertTrue(single.summaryLine.contains("只有一个星期有记录"))
        XCTAssertFalse(single.summaryLine.contains("相差约"))

        let empty = TodayDeepeningPhase13.energyWeekdayCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.windowPoints, 0)
        XCTAssertEqual(empty.outsideWindowPoints, 0)
        XCTAssertEqual(empty.days.map(\.medianValue),
                       [nil, nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("暂无活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
