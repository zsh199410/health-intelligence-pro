import XCTest
@testable import HealthCore

final class HeartDeepeningPhase13Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，近 90 个
    /// 完整日窗口为 9/19–12/17，今天不进窗口；窗口内
    /// 周一至周日天数 13、13、13、13、12、13、13）。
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

    // MARK: - 心率星期几

    func testHeartRateWeekdayCalendar() {
        // 七天各有记录：周一至周日中位数 70/72/74/77/80/66/68
        // （周四同日两条 76/78 算一天、中位 77），最高周五、
        // 最低周六相差 14 次/分；窗口外/今天/未来共 3 条排除
        let points = [
            point(month: 12, day: 14, 70),          // 周一
            point(month: 12, day: 15, hour: 0, 72), // 周二锚点
            point(month: 12, day: 16, 74),          // 周三
            point(month: 12, day: 17, 76),          // 周四
            point(month: 12, day: 17, hour: 20, 78),
            point(month: 12, day: 11, 80),          // 周五
            point(month: 12, day: 12, 66),          // 周六
            point(month: 12, day: 13, 68),          // 周日
            point(month: 9, day: 18, 60),           // 窗口外
            point(month: 12, day: 18, 99),          // 今天不进窗口
            point(month: 12, day: 19, 99),          // 未来排除
        ]
        let result = HeartRateWeekdayCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.days.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.days.map(\.pointCount),
                       [1, 1, 1, 2, 1, 1, 1])
        XCTAssertEqual(result.days.map(\.medianValue),
                       [70, 72, 74, 77, 80, 66, 68])
        XCTAssertEqual(result.windowPoints, 8)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.days[0].lineText.contains("周一"))
        XCTAssertTrue(result.days[0].lineText.contains("有记录 1/13 天"))
        XCTAssertTrue(result.days[4].lineText.contains("有记录 1/12 天"))
        XCTAssertTrue(result.days[4].lineText.contains("中位数 80 次/分"))
        XCTAssertTrue(result.summaryLine.contains("日汇总点按归日计入"))
        XCTAssertTrue(result.summaryLine.contains("节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains("最高周五 80 次/分"))
        XCTAssertTrue(result.summaryLine.contains("最低周六 66 次/分"))
        XCTAssertTrue(result.summaryLine.contains("相差约 14 次/分"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("不判断哪天更好"))
        XCTAssertTrue(result.summaryLine.contains("3 条记录在近 90 个完整日窗口外"))
    }

    // MARK: - 血氧星期几

    func testOxygenWeekdayCalendar() {
        // 周一至周日中位数 97/98/99/96/95/95/93（周六同日
        // 94/96 中位 95、最低 94），最高周三、最低周日
        // 相差 6.0%
        let points = [
            point(month: 12, day: 14, 97),  // 周一
            point(month: 12, day: 15, 98),  // 周二
            point(month: 12, day: 16, 99),  // 周三
            point(month: 12, day: 17, 96),  // 周四
            point(month: 12, day: 11, 95),  // 周五
            point(month: 12, day: 12, 94),  // 周六
            point(month: 12, day: 12, hour: 20, 96),
            point(month: 12, day: 13, 93),  // 周日
        ]
        let result = OxygenWeekdayCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.days.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.days.map(\.medianValue),
                       [97, 98, 99, 96, 95, 95, 93])
        XCTAssertEqual(result.days.map(\.minValue),
                       [97, 98, 99, 96, 95, 94, 93])
        XCTAssertEqual(result.windowPoints, 8)
        XCTAssertEqual(result.outsideWindowPoints, 0)
        XCTAssertTrue(result.days[2].lineText.contains("中位数 99.0%"))
        XCTAssertTrue(result.days[5].lineText.contains("最低 94.0%"))
        XCTAssertTrue(result.summaryLine.contains("最高周三 99.0%"))
        XCTAssertTrue(result.summaryLine.contains("最低周日 93.0%"))
        XCTAssertTrue(result.summaryLine.contains("相差约 6.0%"))
        XCTAssertTrue(result.summaryLine.contains("最低值只是该星期记录里的最低一条"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
    }

    // MARK: - 星期与窗口边界

    func testWeekdayAndWindowBoundaries() {
        // 窗口首日 9/19 周六计入、前一日 9/18 周五窗口外；
        // 12/11 周五 23 时、12/12 周六 0 时、12/13 周日 23 时、
        // 12/14 周一 0 时各归其星期；今天 12/18 不进窗口；
        // 缺周二至周四逐天点名
        let points = [
            point(month: 9, day: 19, 66),            // 周六，窗口首日
            point(month: 9, day: 18, 60),            // 周五，窗口外
            point(month: 12, day: 11, hour: 23, 80), // 周五
            point(month: 12, day: 12, hour: 0, 67),  // 周六锚点
            point(month: 12, day: 13, hour: 23, 68), // 周日
            point(month: 12, day: 14, hour: 0, 76),  // 周一锚点
            point(month: 12, day: 18, 99),           // 今天不进窗口
        ]
        let result = HeartRateWeekdayCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.days.map(\.pointCount),
                       [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(result.days.map(\.recordedDays),
                       [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(result.days.map(\.medianValue),
                       [76, nil, nil, nil, 80, 66.5, 68])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 2)
        XCTAssertTrue(result.days[1].lineText.contains("暂不能判断该星期心率"))
        XCTAssertTrue(result.summaryLine.contains("周二、周三、周四暂无记录"))
    }

    // MARK: - 锚点-only、缺天与空态

    func testAnchoredOnlyMissingDaysAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点也能按归日分星期
        let anchored = [
            point(month: 12, day: 14, hour: 0, 70),  // 周一
            point(month: 12, day: 15, hour: 0, 72),  // 周二
            point(month: 12, day: 12, hour: 0, 66),  // 周六
        ]
        let heartRate = HeartRateWeekdayCalendar.summarize(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(heartRate.days.map(\.medianValue),
                       [70, 72, nil, nil, nil, 66, nil])
        XCTAssertEqual(heartRate.windowPoints, 3)
        XCTAssertTrue(heartRate.summaryLine.contains("日汇总点按归日计入"))
        XCTAssertTrue(heartRate.summaryLine.contains("周三、周四、周五、周日暂无记录"))

        // 只有周一：缺周二至周日点名，不报相差
        let mondayOnly = HeartRateWeekdayCalendar.summarize(
            points: [point(month: 12, day: 14, 70)],
            now: now, calendar: calendar)
        XCTAssertNil(mondayOnly.days[6].medianValue)
        XCTAssertTrue(mondayOnly.summaryLine.contains("只有一个星期有记录"))
        XCTAssertTrue(mondayOnly.summaryLine.contains("周二、周三、周四、周五、周六、周日暂无记录"))
        XCTAssertFalse(mondayOnly.summaryLine.contains("相差约"))

        let oxygen = OxygenWeekdayCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(oxygen.windowPoints, 0)
        XCTAssertTrue(oxygen.days.allSatisfy { $0.medianValue == nil })
        XCTAssertTrue(oxygen.days.allSatisfy { $0.minValue == nil })
        XCTAssertTrue(oxygen.summaryLine.contains("暂不能判断星期几分布"))
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
    }
}
