import XCTest
@testable import HealthCore

final class TodayDeepeningPhase12Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，近 90 个
    /// 完整日窗口为 9/19–12/17，工作日 64 天、周末 26 天，
    /// 今天不进窗口）。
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

    // MARK: - 步数工作日周末

    func testStepsWeekdayWeekendCalendar() {
        // 工作日 12/14 周一 8000、15 日 9000、16 日 10000、
        // 17 日 11000 与同日 12000（5 条 4 天，中位 10000）；
        // 周末 12/12 周六 6000、13 日周日 7000（中位 6500）；
        // 窗口外/今天/未来共 3 条排除
        let points = [
            point(month: 12, day: 14, 8000),
            point(month: 12, day: 15, 9000),
            point(month: 12, day: 16, 10000),
            point(month: 12, day: 17, 11000),
            point(month: 12, day: 17, hour: 20, 12000),
            point(month: 12, day: 12, 6000),
            point(month: 12, day: 13, 7000),
            point(month: 9, day: 18, 6000),   // 窗口外
            point(month: 12, day: 18, hour: 8, 2000),  // 今天不进窗口
            point(month: 12, day: 19, 2000),  // 未来排除
        ]
        let result = TodayDeepeningPhase12.stepsWeekdayWeekendCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.sides.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.sides.map(\.recordedDays), [4, 2])
        XCTAssertEqual(result.sides.map(\.pointCount), [5, 2])
        XCTAssertEqual(result.sides.map(\.medianValue), [10000, 6500])
        XCTAssertEqual(result.windowPoints, 7)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.sides[0].lineText.contains("工作日（周一至周五）"))
        XCTAssertTrue(result.sides[0].lineText.contains("有记录 4/64 天"))
        XCTAssertTrue(result.sides[0].lineText.contains("中位数 10000 步"))
        XCTAssertTrue(result.sides[1].lineText.contains("周末（周六、周日）"))
        XCTAssertTrue(result.summaryLine.contains("工作日中位数高约 3500 步"))
        XCTAssertTrue(result.summaryLine.contains("节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("3 条记录在近 90 个完整日窗口外"))
    }

    // MARK: - 能量工作日周末

    func testEnergyWeekdayWeekendCalendar() {
        // 工作日 400/500/600（中位 500，3 天）；周末
        // 300/350（中位 325，2 天）；今天 1 条排除
        let points = [
            point(month: 12, day: 15, 400),
            point(month: 12, day: 16, 500),
            point(month: 12, day: 17, 600),
            point(month: 12, day: 12, 300),
            point(month: 12, day: 13, 350),
            point(month: 12, day: 18, hour: 8, 100),  // 今天不进窗口
        ]
        let result = TodayDeepeningPhase12.energyWeekdayWeekendCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.sides.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.sides.map(\.recordedDays), [3, 2])
        XCTAssertEqual(result.sides.map(\.pointCount), [3, 2])
        XCTAssertEqual(result.sides.map(\.medianValue), [500, 325])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 1)
        XCTAssertTrue(result.sides[0].lineText.contains("中位数 500 千卡"))
        XCTAssertTrue(result.summaryLine.contains("能量工作日周末"))
        XCTAssertTrue(result.summaryLine.contains("工作日中位数高约 175 千卡"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
    }

    // MARK: - 星期与窗口边界

    func testWeekdayAndWindowBoundaries() {
        // 9/19 周六窗口首日计入周末、12/11 周五 23:59 工作日、
        // 12/12 周六 0:00 零点锚点按归日计入周末、12/13 周日
        // 23:59 周末、12/14 周一 0:00 锚点计入工作日；
        // 9/18 窗口外、12/18 今天排除
        let points = [
            point(month: 9, day: 19, 5000),
            point(month: 12, day: 11, hour: 23, minute: 59, 9000),
            point(month: 12, day: 12, 6000),
            point(month: 12, day: 13, hour: 23, minute: 59, 7000),
            point(month: 12, day: 14, 10000),
            point(month: 9, day: 18, 6000),   // 窗口外
            point(month: 12, day: 18, hour: 8, 2000),  // 今天不进窗口
        ]
        let result = TodayDeepeningPhase12.stepsWeekdayWeekendCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.sides.map(\.recordedDays), [2, 3])
        XCTAssertEqual(result.sides.map(\.pointCount), [2, 3])
        XCTAssertEqual(result.sides.map(\.medianValue), [9500, 6000])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 2)
    }

    // MARK: - 锚点-only 与空态

    func testAnchorOnlyAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点，按归日分边，
        // 工作日 8000/9000/10000 中位 9000，周末缺边点名
        let anchored = [
            point(month: 12, day: 15, 8000),
            point(month: 12, day: 16, 9000),
            point(month: 12, day: 17, 10000),
        ]
        let steps = TodayDeepeningPhase12.stepsWeekdayWeekendCalendar(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(steps.windowPoints, 3)
        XCTAssertEqual(steps.sides.map(\.medianValue), [9000, nil])
        XCTAssertTrue(steps.sides[1].lineText.contains("暂不能判断该边步数"))
        XCTAssertTrue(steps.summaryLine.contains("日汇总点按归日计入"))
        XCTAssertTrue(steps.summaryLine.contains("只有一边有记录"))
        XCTAssertTrue(steps.summaryLine.contains("周末（周六、周日）暂无记录"))

        let empty = TodayDeepeningPhase12.energyWeekdayWeekendCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.windowPoints, 0)
        XCTAssertEqual(empty.outsideWindowPoints, 0)
        XCTAssertEqual(empty.sides.map(\.medianValue), [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("暂无活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
