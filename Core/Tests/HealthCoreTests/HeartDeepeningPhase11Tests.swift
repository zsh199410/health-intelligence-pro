import XCTest
@testable import HealthCore

final class HeartDeepeningPhase11Tests: XCTestCase {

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

    // MARK: - 心率时段

    func testHeartRateDaypartCalendar() {
        // 晨 70/72/74（中位 72，3 天）、午 76/78（中位 77，2 天）、
        // 晚 80/82/84（中位 82，2 天）、夜 65/67（中位 66，2 天）；
        // 零点锚点 2 个单列排除，窗口外/今天/未来共 3 条排除
        let points = [
            point(month: 12, day: 15, hour: 8, 70),
            point(month: 12, day: 16, hour: 8, 72),
            point(month: 12, day: 17, hour: 9, 74),
            point(month: 12, day: 16, hour: 13, 76),
            point(month: 12, day: 17, hour: 14, 78),
            point(month: 12, day: 16, hour: 19, 80),
            point(month: 12, day: 16, hour: 21, 82),
            point(month: 12, day: 17, hour: 20, 84),
            point(month: 12, day: 16, hour: 2, 65),
            point(month: 12, day: 17, hour: 3, 67),
            point(month: 12, day: 16, hour: 0, 71),  // 日汇总锚点
            point(month: 12, day: 17, hour: 0, 73),  // 日汇总锚点
            point(month: 9, day: 18, hour: 8, 60),   // 窗口外
            point(month: 12, day: 18, hour: 8, 99),  // 今天不进窗口
            point(month: 12, day: 19, hour: 8, 99),  // 未来排除
        ]
        let result = HeartRateDaypartCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.recordedDays), [3, 2, 2, 2])
        XCTAssertEqual(result.dayparts.map(\.pointCount), [3, 2, 3, 2])
        XCTAssertEqual(result.dayparts.map(\.medianValue),
                       [72, 77, 82, 66])
        XCTAssertEqual(result.timestampedPoints, 10)
        XCTAssertEqual(result.dayAnchoredPoints, 2)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.dayparts[0].lineText.contains("晨（6–12时）"))
        XCTAssertTrue(result.dayparts[0].lineText.contains("中位数 72 次/分"))
        XCTAssertTrue(result.dayparts[3].lineText.contains("夜（0–6时）"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("2 个日汇总点"))
        XCTAssertTrue(result.summaryLine.contains("已排除在时段分布外"))
        XCTAssertTrue(result.summaryLine.contains("3 条记录在近 90 个完整日窗口外"))
    }

    // MARK: - 血氧时段

    func testOxygenDaypartCalendar() {
        // 晨 97/98（中位 97.5、最低 97）、午 98/99（中位 98.5）、
        // 晚 96/97/98（中位 97、最低 96）、夜 95/96（中位 95.5）
        let points = [
            point(month: 12, day: 16, hour: 8, 97),
            point(month: 12, day: 17, hour: 8, 98),
            point(month: 12, day: 16, hour: 13, 98),
            point(month: 12, day: 17, hour: 13, 99),
            point(month: 12, day: 15, hour: 20, 96),
            point(month: 12, day: 16, hour: 20, 97),
            point(month: 12, day: 17, hour: 20, 98),
            point(month: 12, day: 16, hour: 2, 95),
            point(month: 12, day: 17, hour: 2, 96),
        ]
        let result = OxygenDaypartCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.recordedDays), [2, 2, 3, 2])
        XCTAssertEqual(result.dayparts.map(\.medianValue),
                       [97.5, 98.5, 97, 95.5])
        XCTAssertEqual(result.dayparts.map(\.minValue), [97, 98, 96, 95])
        XCTAssertEqual(result.timestampedPoints, 9)
        XCTAssertEqual(result.dayAnchoredPoints, 0)
        XCTAssertTrue(result.dayparts[2].lineText.contains("中位数 97.0%"))
        XCTAssertTrue(result.dayparts[2].lineText.contains("最低 96.0%"))
        XCTAssertTrue(result.summaryLine.contains("不是夜间最低值"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
    }

    // MARK: - 时段与窗口边界

    func testDaypartAndWindowBoundaries() {
        // 6:00/11:59 晨、12:00 午、18:00/23:59 晚、0:30/5:59 夜、
        // 0:00 整为日汇总锚点；窗口首日 9/19 计入、前一日排除
        let points = [
            point(month: 12, day: 17, hour: 6, 70),
            point(month: 12, day: 17, hour: 11, minute: 59, 72),
            point(month: 12, day: 17, hour: 12, 74),
            point(month: 12, day: 17, hour: 18, 76),
            point(month: 12, day: 17, hour: 23, minute: 59, 78),
            point(month: 12, day: 17, hour: 0, minute: 30, 66),
            point(month: 12, day: 17, hour: 5, minute: 59, 68),
            point(month: 12, day: 17, hour: 0, 71),  // 锚点，不算夜间
            point(month: 9, day: 19, hour: 8, 69),   // 窗口首日计入晨
            point(month: 9, day: 18, hour: 8, 60),   // 窗口外
        ]
        let result = HeartRateDaypartCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.pointCount), [3, 1, 2, 2])
        XCTAssertEqual(result.dayparts.map(\.recordedDays), [2, 1, 1, 1])
        XCTAssertEqual(result.dayparts.map(\.medianValue),
                       [70, 74, 77, 67])
        XCTAssertEqual(result.dayAnchoredPoints, 1)
        XCTAssertEqual(result.outsideWindowPoints, 1)
    }

    // MARK: - 锚点-only 与空态

    func testAnchoredOnlyAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点时暂不能判断时段分布，
        // 绝不把锚点算作夜间记录
        let anchored = [
            point(month: 12, day: 15, hour: 0, 70),
            point(month: 12, day: 16, hour: 0, 72),
            point(month: 12, day: 17, hour: 0, 74),
        ]
        let heartRate = HeartRateDaypartCalendar.summarize(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(heartRate.timestampedPoints, 0)
        XCTAssertEqual(heartRate.dayAnchoredPoints, 3)
        XCTAssertTrue(heartRate.dayparts.allSatisfy {
            $0.medianValue == nil && $0.recordedDays == 0
        })
        XCTAssertTrue(heartRate.dayparts[3].lineText.contains("不算夜间记录"))
        XCTAssertTrue(heartRate.summaryLine.contains("暂不能判断时段分布"))
        XCTAssertTrue(heartRate.summaryLine.contains("不等于夜间测的"))
        XCTAssertTrue(heartRate.summaryLine.contains("不代表心率正常"))

        let oxygen = OxygenDaypartCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(oxygen.timestampedPoints, 0)
        XCTAssertEqual(oxygen.dayAnchoredPoints, 0)
        XCTAssertTrue(oxygen.summaryLine.contains("暂不能判断时段分布"))
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
    }
}
