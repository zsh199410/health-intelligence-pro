import XCTest
@testable import HealthCore

final class TodayDeepeningPhase14Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，近 365 个
    /// 完整日窗口为 2025-12-18–2026-12-17，一月至十二月
    /// 窗口天数 31/28/31/30/31/30/31/31/30/31/30/31，
    /// 十二月由去年 12/18–12/31 与今年 12/1–12/17 合并，
    /// 今天不进窗口）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(year: Int = 2026, month: Int, day: Int,
                       hour: Int = 0, minute: Int = 0,
                       _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: year, month: month, day: day,
                                 hour: hour, minute: minute))!,
                   value: value)
    }

    // MARK: - 步数月份

    func testStepsMonthCalendar() {
        // 一月同日两条 7000/9000（算一天，中位 8000），
        // 其余各月一条，中位最高六月 12000、最低十二月
        // 7000；窗口外/今天/未来共 3 条排除
        let points = [
            point(month: 1, day: 15, 7000),
            point(month: 1, day: 15, hour: 20, 9000),
            point(month: 2, day: 15, 8500),
            point(month: 3, day: 15, 9000),
            point(month: 4, day: 15, 9500),
            point(month: 5, day: 15, 10000),
            point(month: 6, day: 15, 12000),
            point(month: 7, day: 15, 11500),
            point(month: 8, day: 15, 11000),
            point(month: 9, day: 15, 10500),
            point(month: 10, day: 15, 10000),
            point(month: 11, day: 15, 9000),
            point(month: 12, day: 17, 7000),
            point(year: 2025, month: 12, day: 17, 6000),  // 窗口外
            point(month: 12, day: 18, hour: 8, 2000),  // 今天不进窗口
            point(month: 12, day: 19, 2000),  // 未来排除
        ]
        let result = TodayDeepeningPhase14.stepsMonthCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.months.map(\.pointCount),
                       [2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.months.map(\.medianValue),
                       [8000, 8500, 9000, 9500, 10000, 12000,
                        11500, 11000, 10500, 10000, 9000, 7000])
        XCTAssertEqual(result.windowPoints, 13)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.months[0].lineText.contains("一月"))
        XCTAssertTrue(result.months[0].lineText.contains("有记录 1/31 天"))
        XCTAssertTrue(result.months[0].lineText.contains("中位数 8000 步"))
        XCTAssertTrue(result.months[1].lineText.contains("有记录 1/28 天"))
        XCTAssertTrue(result.summaryLine.contains("最高六月 12000 步"))
        XCTAssertTrue(result.summaryLine.contains("最低十二月 7000 步"))
        XCTAssertTrue(result.summaryLine.contains("相差约 5000 步"))
        XCTAssertTrue(result.summaryLine.contains("不同年份的同月合并"))
        XCTAssertTrue(result.summaryLine.contains("不直接比条数多少"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("3 条记录在近 365 个完整日窗口外"))
    }

    // MARK: - 能量月份

    func testEnergyMonthCalendar() {
        // 一月至十二月中位 400/420/450/480/520/650/620/
        // 600/560/500/450/350，最高六月、最低十二月；
        // 今天 1 条排除
        let points = [
            point(month: 1, day: 15, 400),
            point(month: 2, day: 15, 420),
            point(month: 3, day: 15, 450),
            point(month: 4, day: 15, 480),
            point(month: 5, day: 15, 520),
            point(month: 6, day: 15, 650),
            point(month: 7, day: 15, 620),
            point(month: 8, day: 15, 600),
            point(month: 9, day: 15, 560),
            point(month: 10, day: 15, 500),
            point(month: 11, day: 15, 450),
            point(month: 12, day: 17, 350),
            point(month: 12, day: 18, hour: 8, 100),  // 今天不进窗口
        ]
        let result = TodayDeepeningPhase14.energyMonthCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.months.map(\.medianValue),
                       [400, 420, 450, 480, 520, 650,
                        620, 600, 560, 500, 450, 350])
        XCTAssertEqual(result.windowPoints, 12)
        XCTAssertEqual(result.outsideWindowPoints, 1)
        XCTAssertTrue(result.months[5].lineText.contains("中位数 650 千卡"))
        XCTAssertTrue(result.summaryLine.contains("能量月份"))
        XCTAssertTrue(result.summaryLine.contains("最高六月 650 千卡"))
        XCTAssertTrue(result.summaryLine.contains("最低十二月 350 千卡"))
        XCTAssertTrue(result.summaryLine.contains("相差约 300 千卡"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
    }

    // MARK: - 月份与窗口边界

    func testMonthAndWindowBoundaries() {
        // 2025-12-18 0:00 窗口首日零点锚点归十二月、
        // 2026-01-01 0:00 归一月、02-28 23:59 归二月、
        // 03-01 0:00 归三月、12-17 23:59 窗口末日归
        // 十二月（跨年同月合并两天，中位 10000）；
        // 2025-12-17 窗口外、12-18 今天排除；
        // 四月至十一月缺月点名
        let points = [
            point(year: 2025, month: 12, day: 18, 9000),
            point(month: 1, day: 1, 8000),
            point(month: 2, day: 28, hour: 23, minute: 59, 8500),
            point(month: 3, day: 1, 9000),
            point(month: 12, day: 17, hour: 23, minute: 59, 11000),
            point(year: 2025, month: 12, day: 17, 6000),  // 窗口外
            point(month: 12, day: 18, hour: 8, 2000),  // 今天不进窗口
        ]
        let result = TodayDeepeningPhase14.stepsMonthCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(result.months.map(\.pointCount),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(result.months.map(\.medianValue),
                       [8000, 8500, 9000, nil, nil, nil,
                        nil, nil, nil, nil, nil, 10000])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 2)
        XCTAssertTrue(result.summaryLine.contains(
            "四月、五月、六月、七月、八月、九月、十月、十一月暂无记录"))
        XCTAssertTrue(result.months[3].lineText.contains("暂不能判断该月步数"))
        XCTAssertTrue(result.months[11].lineText.contains("有记录 2/31 天"))
    }

    // MARK: - 锚点-only、单月与空态

    func testAnchorOnlySingleMonthAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点，按归日所在
        // 月份计入，一月至三月 8000/9000/10000，
        // 四月至十二月缺月点名
        let anchored = [
            point(month: 1, day: 15, 8000),
            point(month: 2, day: 15, 9000),
            point(month: 3, day: 15, 10000),
        ]
        let steps = TodayDeepeningPhase14.stepsMonthCalendar(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(steps.windowPoints, 3)
        XCTAssertEqual(steps.months.map(\.medianValue),
                       [8000, 9000, 10000, nil, nil, nil,
                        nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(steps.months[3].lineText.contains("暂不能判断该月步数"))
        XCTAssertTrue(steps.summaryLine.contains("日汇总点按归日计入"))
        XCTAssertTrue(steps.summaryLine.contains("相差约 2000 步"))
        XCTAssertTrue(steps.summaryLine.contains(
            "四月、五月、六月、七月、八月、九月、十月、十一月、十二月暂无记录"))

        // 只有一个月份有记录时不报相差
        let single = TodayDeepeningPhase14.stepsMonthCalendar(
            points: [point(month: 12, day: 17, 8000)],
            now: now, calendar: calendar)
        XCTAssertTrue(single.summaryLine.contains("只有一个月份有记录"))
        XCTAssertFalse(single.summaryLine.contains("相差约"))

        let empty = TodayDeepeningPhase14.energyMonthCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.windowPoints, 0)
        XCTAssertEqual(empty.outsideWindowPoints, 0)
        XCTAssertEqual(empty.months.map(\.medianValue),
                       [nil, nil, nil, nil, nil, nil,
                        nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("暂无活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
