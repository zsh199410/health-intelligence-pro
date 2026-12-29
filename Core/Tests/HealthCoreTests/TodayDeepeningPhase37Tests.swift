import XCTest
@testable import HealthCore

final class TodayDeepeningPhase37Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；
    /// 近154天为 2026-07-17–12-17、此前154天为
    /// 2026-02-13–07-16，今天不进窗口）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12, minute: 0))!
    }

    /// 辅助函数无默认参数，调用逐项显式传全（145 教训）。
    private func point(year: Int, month: Int, day: Int,
                       hour: Int, minute: Int,
                       value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: year, month: month, day: day,
                                 hour: hour, minute: minute))!,
                   value: value)
    }

    // MARK: - 步数近154天对照

    func testStepsRolling154() {
        // 此前154天 3 天 7000/8000/9000 中位 8000
        // 范围 7000 至 9000；近154天 4 天 5 条
        // （12-10 同日两条算一天）
        // 9000/9500/10000/11000/12000 中位 10000
        // 范围 9000 至 12000，高 2000 步、天数不同提示；
        // 窗口之前/今天/未来各 1 条单列
        let points = [
            point(year: 2026, month: 2, day: 13, hour: 0, minute: 0, value: 7000),
            point(year: 2026, month: 7, day: 10, hour: 0, minute: 0, value: 8000),
            point(year: 2026, month: 7, day: 16, hour: 0, minute: 0, value: 9000),
            point(year: 2026, month: 7, day: 17, hour: 0, minute: 0, value: 9000),
            point(year: 2026, month: 12, day: 10, hour: 0, minute: 0, value: 10000),
            point(year: 2026, month: 12, day: 10, hour: 20, minute: 0, value: 11000),
            point(year: 2026, month: 12, day: 14, hour: 0, minute: 0, value: 9500),
            point(year: 2026, month: 12, day: 17, hour: 0, minute: 0, value: 12000),
            point(year: 2026, month: 2, day: 12, hour: 0, minute: 0, value: 6000),
            point(year: 2026, month: 12, day: 18, hour: 8, minute: 0, value: 2000),
            point(year: 2026, month: 12, day: 19, hour: 0, minute: 0, value: 2000),
        ]
        let result = TodayDeepeningPhase37.stepsRolling154(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label), ["近154天", "此前154天"])
        XCTAssertEqual(result.segments.map(\.recordedDays), [4, 3])
        XCTAssertEqual(result.segments.map(\.pointCount), [5, 3])
        XCTAssertEqual(result.segments.map(\.medianValue), [10000, 8000])
        XCTAssertEqual(result.segments.map(\.minValue), [9000, 7000])
        XCTAssertEqual(result.segments.map(\.maxValue), [12000, 9000])
        XCTAssertEqual(result.windowPoints, 8)
        XCTAssertEqual(result.outsideWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.segments[0].lineText.contains("近154天"))
        XCTAssertTrue(result.segments[0].lineText.contains("有记录 4/154 天"))
        XCTAssertTrue(result.segments[0].lineText.contains("中位数 10000 步"))
        XCTAssertTrue(result.segments[0].lineText.contains("范围 9000 至 12000 步"))
        XCTAssertTrue(result.segments[1].lineText.contains("有记录 3/154 天"))
        XCTAssertTrue(result.segments[1].lineText.contains("范围 7000 至 9000 步"))
        XCTAssertTrue(result.summaryLine.contains("步数近154天对照"))
        XCTAssertTrue(result.summaryLine.contains("近154天高约 2000 步"))
        XCTAssertTrue(result.summaryLine.contains("两段有记录天数不同"))
        XCTAssertTrue(result.summaryLine.contains("易被单日记录左右"))
        XCTAssertTrue(result.summaryLine.contains("每段 154 天约二十二周"))
        XCTAssertTrue(result.summaryLine.contains("中位数仍可能被连续十九二十周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains("十九期近28天对照"))
        XCTAssertTrue(result.summaryLine.contains("二十期近35天对照"))
        XCTAssertTrue(result.summaryLine.contains("二十一期近42天对照"))
        XCTAssertTrue(result.summaryLine.contains("二十二期近49天对照"))
        XCTAssertTrue(result.summaryLine.contains("二十三期近56天对照"))
        XCTAssertTrue(result.summaryLine.contains("二十四期近63天对照"))
        XCTAssertTrue(result.summaryLine.contains("二十五期近70天对照"))
        XCTAssertTrue(result.summaryLine.contains("二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照"))
        XCTAssertTrue(result.summaryLine.contains("比 147 天窗稍稳"))
        XCTAssertTrue(result.summaryLine.contains("只看个大概"))
        XCTAssertTrue(result.summaryLine.contains("滚动窗口"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录在近 308 个完整日窗口之前"))
        XCTAssertTrue(result.summaryLine.contains("1 条是今天的记录"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    // MARK: - 能量近154天对照

    func testEnergyRolling154() {
        // 此前154天 400/450/500 中位 450 范围 400 至 500；
        // 近154天 500/550/600 中位 550 范围 500 至 600，
        // 高 100 千卡；两段同为 3 天，无天数不同提示；
        // 今天 1 条单列
        let points = [
            point(year: 2026, month: 2, day: 13, hour: 0, minute: 0, value: 400),
            point(year: 2026, month: 7, day: 10, hour: 0, minute: 0, value: 450),
            point(year: 2026, month: 7, day: 16, hour: 0, minute: 0, value: 500),
            point(year: 2026, month: 7, day: 17, hour: 0, minute: 0, value: 500),
            point(year: 2026, month: 12, day: 10, hour: 0, minute: 0, value: 550),
            point(year: 2026, month: 12, day: 17, hour: 0, minute: 0, value: 600),
            point(year: 2026, month: 12, day: 18, hour: 8, minute: 0, value: 100),
        ]
        let result = TodayDeepeningPhase37.energyRolling154(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.pointCount), [3, 3])
        XCTAssertEqual(result.segments.map(\.medianValue), [550, 450])
        XCTAssertEqual(result.segments.map(\.minValue), [500, 400])
        XCTAssertEqual(result.segments.map(\.maxValue), [600, 500])
        XCTAssertEqual(result.windowPoints, 6)
        XCTAssertEqual(result.outsideWindowPoints, 0)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 0)
        XCTAssertTrue(result.segments[0].lineText.contains("中位数 550 千卡"))
        XCTAssertTrue(result.segments[0].lineText.contains("范围 500 至 600 千卡"))
        XCTAssertTrue(result.summaryLine.contains("能量近154天对照"))
        XCTAssertTrue(result.summaryLine.contains("近154天高约 100 千卡"))
        XCTAssertFalse(result.summaryLine.contains("两段有记录天数不同"))
        XCTAssertTrue(result.summaryLine.contains("中位数仍可能被连续十九二十周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
    }

    // MARK: - 段边界

    func testSegmentBoundaries() {
        // 02-12 23:59 窗口之前、02-13 00:00 此前154天
        // 首日、07-16 23:59 此前末日、07-17 00:00
        // 近154天首日零点锚点、12-17 23:59 近154天末日、
        // 12-18 00:00 今天、12-18 20:00 未来（晚于 now）；
        // 两段各 2 天中位同为 8000
        let points = [
            point(year: 2026, month: 2, day: 12, hour: 23, minute: 59, value: 6000),
            point(year: 2026, month: 2, day: 13, hour: 0, minute: 0, value: 8000),
            point(year: 2026, month: 7, day: 16, hour: 23, minute: 59, value: 8000),
            point(year: 2026, month: 7, day: 17, hour: 0, minute: 0, value: 8000),
            point(year: 2026, month: 12, day: 17, hour: 23, minute: 59, value: 8000),
            point(year: 2026, month: 12, day: 18, hour: 0, minute: 0, value: 2000),
            point(year: 2026, month: 12, day: 18, hour: 20, minute: 0, value: 2000),
        ]
        let result = TodayDeepeningPhase37.stepsRolling154(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.pointCount), [2, 2])
        XCTAssertEqual(result.segments.map(\.medianValue), [8000, 8000])
        XCTAssertEqual(result.windowPoints, 4)
        XCTAssertEqual(result.outsideWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.summaryLine.contains("两段中位数相同（8000 步）"))
        XCTAssertFalse(result.summaryLine.contains("两段有记录天数不同"))
    }

    // MARK: - 锚点-only、单段与空态

    func testAnchorOnlySingleSegmentAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点，按归日所在段
        // 计入；只有近154天有记录时此前段点名不能对照、
        // 不报相差，空段中位/范围 nil 不填零
        let anchored = [
            point(year: 2026, month: 12, day: 10, hour: 0, minute: 0, value: 9000),
            point(year: 2026, month: 12, day: 17, hour: 0, minute: 0, value: 11000),
        ]
        let steps = TodayDeepeningPhase37.stepsRolling154(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(steps.windowPoints, 2)
        XCTAssertEqual(steps.segments.map(\.recordedDays), [2, 0])
        XCTAssertEqual(steps.segments.map(\.medianValue), [10000, nil])
        XCTAssertEqual(steps.segments.map(\.minValue), [9000, nil])
        XCTAssertEqual(steps.segments.map(\.maxValue), [11000, nil])
        XCTAssertTrue(steps.segments[1].lineText.contains("暂不能判断该段步数"))
        XCTAssertTrue(steps.summaryLine.contains("日汇总点按归日所在段计入"))
        XCTAssertTrue(steps.summaryLine.contains("此前154天暂无步数记录"))
        XCTAssertTrue(steps.summaryLine.contains("两段不能对照"))
        XCTAssertFalse(steps.summaryLine.contains("高约"))
        XCTAssertFalse(steps.summaryLine.contains("低约"))

        let empty = TodayDeepeningPhase37.energyRolling154(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.windowPoints, 0)
        XCTAssertEqual(empty.outsideWindowPoints, 0)
        XCTAssertEqual(empty.todayPoints, 0)
        XCTAssertEqual(empty.futurePoints, 0)
        XCTAssertEqual(empty.segments.map(\.medianValue), [nil, nil])
        XCTAssertEqual(empty.segments.map(\.minValue), [nil, nil])
        XCTAssertEqual(empty.segments.map(\.maxValue), [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("暂无活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}
