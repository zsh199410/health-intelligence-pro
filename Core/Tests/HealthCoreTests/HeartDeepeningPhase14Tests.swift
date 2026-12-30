import XCTest
@testable import HealthCore

final class HeartDeepeningPhase14Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，近 365 个
    /// 完整日窗口为 2025-12-18–2026-12-17，今天不进窗口；
    /// 窗口内一月至十二月天数 31、28、31、30、31、30、
    /// 31、31、30、31、30、31，十二月跨年合并 14+17 天）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(year: Int = 2026, month: Int, day: Int,
                       hour: Int = 8, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: year, month: month, day: day,
                                 hour: hour))!,
                   value: value)
    }

    // MARK: - 心率月份

    func testHeartRateMonthCalendar() {
        // 十二月各有记录：一月至十一月中位数 70…90，十二月
        // 2026 年 92 与 2025 年 94 跨年合并中位 93、算两天，
        // 最高十二月、最低一月相差 23 次/分；窗口外/今天/
        // 未来共 3 条排除
        let points = [
            point(month: 1, day: 15, 70),
            point(month: 2, day: 15, 72),
            point(month: 3, day: 15, 74),
            point(month: 4, day: 15, 76),
            point(month: 5, day: 15, 78),
            point(month: 6, day: 15, 80),
            point(month: 7, day: 15, 82),
            point(month: 8, day: 15, 84),
            point(month: 9, day: 15, 86),
            point(month: 10, day: 15, 88),
            point(month: 11, day: 15, 90),
            point(month: 12, day: 15, 92),
            point(year: 2025, month: 12, day: 20, 94),
            point(year: 2025, month: 12, day: 17, 60), // 窗口外
            point(month: 12, day: 18, 99),             // 今天不进窗口
            point(month: 12, day: 19, 99),             // 未来排除
        ]
        let result = HeartRateMonthCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.months.map(\.pointCount),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.months.map(\.medianValue),
                       [70, 72, 74, 76, 78, 80, 82, 84, 86, 88, 90, 93])
        XCTAssertEqual(result.windowPoints, 13)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.months[0].lineText.contains("一月"))
        XCTAssertTrue(result.months[0].lineText.contains("有记录 1/31 天"))
        XCTAssertTrue(result.months[1].lineText.contains("有记录 1/28 天"))
        XCTAssertTrue(result.months[11].lineText.contains("有记录 2/31 天"))
        XCTAssertTrue(result.months[11].lineText.contains("中位数 93 次/分"))
        XCTAssertTrue(result.summaryLine.contains("不同年份的同月合并"))
        XCTAssertTrue(result.summaryLine.contains("日汇总点按归日计入"))
        XCTAssertTrue(result.summaryLine.contains("最高十二月 93 次/分"))
        XCTAssertTrue(result.summaryLine.contains("最低一月 70 次/分"))
        XCTAssertTrue(result.summaryLine.contains("相差约 23 次/分"))
        XCTAssertTrue(result.summaryLine.contains("分母逐月分开"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("不判断哪个月更好"))
        XCTAssertTrue(result.summaryLine.contains("3 条记录在近 365 个完整日窗口外"))
    }

    // MARK: - 血氧月份

    func testOxygenMonthCalendar() {
        // 一月至十二月中位数 97/98/99/96/95/93/95/96/97/98/
        // 99/93（六月同日 94/92 中位 93、最低 92，算一天），
        // 最高三月、十一月并列，最低六月、十二月并列，
        // 相差 6.0%
        let points = [
            point(month: 1, day: 15, 97),
            point(month: 2, day: 15, 98),
            point(month: 3, day: 15, 99),
            point(month: 4, day: 15, 96),
            point(month: 5, day: 15, 95),
            point(month: 6, day: 15, 94),
            point(month: 6, day: 15, hour: 20, 92),
            point(month: 7, day: 15, 95),
            point(month: 8, day: 15, 96),
            point(month: 9, day: 15, 97),
            point(month: 10, day: 15, 98),
            point(month: 11, day: 15, 99),
            point(month: 12, day: 15, 93),
        ]
        let result = OxygenMonthCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.months.map(\.pointCount),
                       [1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.months.map(\.medianValue),
                       [97, 98, 99, 96, 95, 93, 95, 96, 97, 98, 99, 93])
        XCTAssertEqual(result.months.map(\.minValue),
                       [97, 98, 99, 96, 95, 92, 95, 96, 97, 98, 99, 93])
        XCTAssertEqual(result.windowPoints, 13)
        XCTAssertEqual(result.outsideWindowPoints, 0)
        XCTAssertTrue(result.months[2].lineText.contains("中位数 99.0%"))
        XCTAssertTrue(result.months[5].lineText.contains("最低 92.0%"))
        XCTAssertTrue(result.summaryLine.contains("最高三月、十一月 99.0%"))
        XCTAssertTrue(result.summaryLine.contains("最低六月、十二月 93.0%"))
        XCTAssertTrue(result.summaryLine.contains("相差约 6.0%"))
        XCTAssertTrue(result.summaryLine.contains("最低值只是该月记录里的最低一条"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
    }

    // MARK: - 月份与窗口边界

    func testMonthAndWindowBoundaries() {
        // 窗口首日 2025-12-18 零点锚点计入十二月、前一日
        // 2025-12-17 窗口外；2026-01-01 零点归一月、
        // 02-28 23 时归二月、03-01 零点归三月、12-17 23 时
        // 为窗口末日归十二月；今天 12-18 不进窗口；
        // 缺四月至十一月逐月点名
        let points = [
            point(year: 2025, month: 12, day: 18, hour: 0, 90),
            point(year: 2025, month: 12, day: 17, hour: 23, 60),
            point(month: 1, day: 1, hour: 0, 70),
            point(month: 2, day: 28, hour: 23, 72),
            point(month: 3, day: 1, hour: 0, 74),
            point(month: 12, day: 17, hour: 23, 92),
            point(month: 12, day: 18, 99),
        ]
        let result = HeartRateMonthCalendar.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.pointCount),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(result.months.map(\.medianValue),
                       [70, 72, 74, nil, nil, nil, nil, nil, nil, nil,
                        nil, 91])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 2)
        XCTAssertTrue(result.months[3].lineText.contains("暂不能判断该月心率"))
        XCTAssertTrue(result.summaryLine.contains(
            "四月、五月、六月、七月、八月、九月、十月、十一月暂无记录"))
    }

    // MARK: - 锚点-only、缺月与空态

    func testAnchoredOnlyMissingMonthsAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点也能按归日分月份
        let anchored = [
            point(month: 1, day: 1, hour: 0, 70),
            point(month: 2, day: 1, hour: 0, 72),
            point(month: 12, day: 1, hour: 0, 92),
        ]
        let heartRate = HeartRateMonthCalendar.summarize(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(heartRate.months.map(\.medianValue),
                       [70, 72, nil, nil, nil, nil, nil, nil, nil, nil,
                        nil, 92])
        XCTAssertEqual(heartRate.windowPoints, 3)
        XCTAssertTrue(heartRate.summaryLine.contains("日汇总点按归日计入"))
        XCTAssertTrue(heartRate.summaryLine.contains(
            "三月、四月、五月、六月、七月、八月、九月、十月、十一月暂无记录"))

        // 只有一月：缺二月至十二月点名，不报相差
        let januaryOnly = HeartRateMonthCalendar.summarize(
            points: [point(month: 1, day: 15, 70)],
            now: now, calendar: calendar)
        XCTAssertNil(januaryOnly.months[11].medianValue)
        XCTAssertTrue(januaryOnly.summaryLine.contains("只有一个月份有记录"))
        XCTAssertTrue(januaryOnly.summaryLine.contains(
            "二月、三月、四月、五月、六月、七月、八月、九月、十月、十一月、十二月暂无记录"))
        XCTAssertFalse(januaryOnly.summaryLine.contains("相差约"))

        let oxygen = OxygenMonthCalendar.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(oxygen.windowPoints, 0)
        XCTAssertTrue(oxygen.months.allSatisfy { $0.medianValue == nil })
        XCTAssertTrue(oxygen.months.allSatisfy { $0.minValue == nil })
        XCTAssertTrue(oxygen.summaryLine.contains("暂不能判断月份分布"))
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
    }
}
