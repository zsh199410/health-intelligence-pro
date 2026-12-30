import XCTest
@testable import HealthCore

final class HeartDeepeningPhase12Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，近 90 个
    /// 完整日窗口为 9/19–12/17，今天不进窗口；窗口内
    /// 工作日 64 天、周末 26 天）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(month: Int, day: Int, hour: Int = 8,
                       _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: 2026, month: month, day: day,
                                 hour: hour))!,
                   value: value)
    }

    // MARK: - 心率工作日周末

    func testHeartRateWeekdayWeekendCalendar() {
        // 工作日 70/72/74/76/78（中位 74，4 天 5 条，含周二
        // 零点日汇总锚点按归日计入）、周末 66/68（中位 67，
        // 2 天）；窗口外/今天/未来共 3 条排除
        let points = [
            point(month: 12, day: 14, 70),          // 周一
            point(month: 12, day: 15, hour: 0, 72), // 周二锚点
            point(month: 12, day: 16, 74),          // 周三
            point(month: 12, day: 17, 76),          // 周四
            point(month: 12, day: 17, hour: 20, 78),
            point(month: 12, day: 12, 66),          // 周六
            point(month: 12, day: 13, 68),          // 周日
            point(month: 9, day: 18, 60),           // 窗口外
            point(month: 12, day: 18, 99),          // 今天不进窗口
            point(month: 12, day: 19, 99),          // 未来排除
        ]
        let result = HeartRateWeekdayWeekendCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.sides.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.sides.map(\.recordedDays), [4, 2])
        XCTAssertEqual(result.sides.map(\.pointCount), [5, 2])
        XCTAssertEqual(result.sides.map(\.medianValue), [74, 67])
        XCTAssertEqual(result.windowPoints, 7)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.sides[0].lineText.contains("工作日（周一至周五）"))
        XCTAssertTrue(result.sides[0].lineText.contains("有记录 4/64 天"))
        XCTAssertTrue(result.sides[0].lineText.contains("中位数 74 次/分"))
        XCTAssertTrue(result.sides[1].lineText.contains("周末（周六、周日）"))
        XCTAssertTrue(result.summaryLine.contains("日汇总点按归日计入"))
        XCTAssertTrue(result.summaryLine.contains("节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains("工作日中位数高约 7 次/分"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("3 条记录在近 90 个完整日窗口外"))
    }

    // MARK: - 血氧工作日周末

    func testOxygenWeekdayWeekendCalendar() {
        // 工作日 97/98/99（中位 98、最低 97）、
        // 周末 95/96（中位 95.5、最低 95），相差 2.5%
        let points = [
            point(month: 12, day: 15, 97),  // 周二
            point(month: 12, day: 16, 98),  // 周三
            point(month: 12, day: 17, 99),  // 周四
            point(month: 12, day: 12, 95),  // 周六
            point(month: 12, day: 13, 96),  // 周日
        ]
        let result = OxygenWeekdayWeekendCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.sides.map(\.recordedDays), [3, 2])
        XCTAssertEqual(result.sides.map(\.medianValue), [98, 95.5])
        XCTAssertEqual(result.sides.map(\.minValue), [97, 95])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 0)
        XCTAssertTrue(result.sides[0].lineText.contains("中位数 98.0%"))
        XCTAssertTrue(result.sides[1].lineText.contains("最低 95.0%"))
        XCTAssertTrue(result.summaryLine.contains("工作日中位数高约 2.5%"))
        XCTAssertTrue(result.summaryLine.contains("最低值只是该边记录里的最低一条"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
    }

    // MARK: - 星期与窗口边界

    func testWeekdayAndWindowBoundaries() {
        // 窗口首日 9/19 周六计入周末、前一日 9/18 周五窗口外；
        // 12/11 周五与 12/14 周一工作日，12/12 周六与
        // 12/13 周日周末；今天 12/18 不进窗口
        let points = [
            point(month: 9, day: 19, 66),   // 周六，窗口首日
            point(month: 9, day: 18, 60),   // 周五，窗口外
            point(month: 12, day: 11, 70),  // 周五
            point(month: 12, day: 12, 67),  // 周六
            point(month: 12, day: 13, 68),  // 周日
            point(month: 12, day: 14, 76),  // 周一
            point(month: 12, day: 18, 99),  // 今天不进窗口
        ]
        let result = HeartRateWeekdayWeekendCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.sides.map(\.pointCount), [2, 3])
        XCTAssertEqual(result.sides.map(\.recordedDays), [2, 3])
        XCTAssertEqual(result.sides.map(\.medianValue), [73, 67])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 2)
    }

    // MARK: - 锚点-only、缺边与空态

    func testAnchoredOnlyMissingSideAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点也能按归日分边
        // （与十一期时段排除锚点不同）
        let anchored = [
            point(month: 12, day: 14, hour: 0, 70),  // 周一
            point(month: 12, day: 15, hour: 0, 72),  // 周二
            point(month: 12, day: 12, hour: 0, 66),  // 周六
        ]
        let heartRate = HeartRateWeekdayWeekendCalendar.summarize(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(heartRate.sides.map(\.medianValue), [71, 66])
        XCTAssertEqual(heartRate.windowPoints, 3)
        XCTAssertTrue(heartRate.summaryLine.contains("日汇总点按归日计入"))

        // 只有工作日：缺周末点名，不报相差
        let weekdayOnly = HeartRateWeekdayWeekendCalendar.summarize(
            points: [point(month: 12, day: 14, 70)],
            now: now, calendar: calendar)
        XCTAssertNil(weekdayOnly.sides[1].medianValue)
        XCTAssertTrue(weekdayOnly.sides[1].lineText.contains("暂不能判断该边心率"))
        XCTAssertTrue(weekdayOnly.summaryLine.contains("只有一边有记录"))
        XCTAssertTrue(weekdayOnly.summaryLine.contains("周末（周六、周日）暂无记录"))

        let oxygen = OxygenWeekdayWeekendCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(oxygen.windowPoints, 0)
        XCTAssertTrue(oxygen.sides.allSatisfy { $0.medianValue == nil })
        XCTAssertTrue(oxygen.summaryLine.contains("暂不能判断工作日与周末分布"))
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
    }
}
