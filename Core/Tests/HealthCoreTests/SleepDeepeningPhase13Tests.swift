import XCTest
@testable import HealthCore

final class SleepDeepeningPhase13Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午（星期已用 date 核：12/11 周五、
    /// 12/12 周六、12/13 周日、12/14 周一）；近 90 个完整日按醒来日为
    /// 2026-09-19（周六）至 12-17（周四），周一至周日各 13、13、13、
    /// 13、12、13、13 天。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }
    /// 主睡眠一夜：指定醒来日 07:00 醒，睡着 minutes 分钟（单段）。
    private func night(day: Int, minutes: Int = 480,
                       month: Int = 12) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 7))!
        return [SleepInterval(
            start: end.addingTimeInterval(TimeInterval(-minutes * 60)),
            end: end, stage: .core)]
    }
    /// 带间隔的一夜：睡着 asleep 分钟、首末跨度 span 分钟
    /// （中间一段未睡着间隔 <2 小时，仍归一夜），07:00 醒。
    private func gappedNight(day: Int, asleep: Int, span: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: 12, day: day, hour: 7))!
        let secondStart = end.addingTimeInterval(TimeInterval(-180 * 60))
        let firstEnd = end.addingTimeInterval(TimeInterval(-span * 60 + (asleep - 180) * 60))
        let firstStart = end.addingTimeInterval(TimeInterval(-span * 60))
        return [
            SleepInterval(start: firstStart, end: firstEnd, stage: .core),
            SleepInterval(start: secondStart, end: end, stage: .core),
        ]
    }

    func testDurationWeekdayDistribution() {
        // 七天各 1 夜：周一 12/14 睡 480、周二 12/15 睡 420、
        // 周三 12/16 睡 540、周四 12/17 睡 450、周五 12/11 睡 510、
        // 周六 12/12 睡 600、周日 12/13 睡 570；各占 14.3%，
        // 最高周六、最低周二，相差 180 分钟。
        // 9/18 窗口外、今天醒来不进完整日、未来排除。
        var samples: [SleepInterval] = []
        samples += night(day: 14, minutes: 480)
        samples += night(day: 15, minutes: 420)
        samples += night(day: 16, minutes: 540)
        samples += night(day: 17, minutes: 450)
        samples += night(day: 11, minutes: 510)
        samples += night(day: 12, minutes: 600)
        samples += night(day: 13, minutes: 570)
        samples += night(day: 18, month: 9)
        samples += night(day: 18)
        samples += night(day: 25)
        let report = SleepDeepeningPhase13.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.calendar.groups.map(\.nights),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(report.calendar.groups.map(\.label),
                       ["周一醒来", "周二醒来", "周三醒来", "周四醒来",
                        "周五醒来", "周六醒来", "周日醒来"])
        XCTAssertEqual(report.calendar.totalNights, 7)
        XCTAssertEqual(report.calendar.groups[0].share ?? -1, 1.0 / 7.0,
                       accuracy: 0.001)
        XCTAssertEqual(report.calendar.groups.map { $0.medianMinutes ?? -1 },
                       [480, 420, 540, 450, 510, 600, 570])
        XCTAssertTrue(report.calendar.groups[0].durationLineText.contains("占 14.3%"))
        XCTAssertTrue(report.calendar.groups[0].durationLineText.contains("8 小时 0 分钟"))
        XCTAssertTrue(report.calendar.groups[5].durationLineText.contains("周六醒来：1 夜"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("近 90 个完整日共 7 夜"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("节假日和调休不识别"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains(
            "时长中位最高的是周六、最低的是周二"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("相差约 3 小时 0 分钟"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("不判断哪天睡得更好"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains(
            "记录少的星期几中位数易被单夜左右"))
        XCTAssertEqual(report.calendar.outsideWindowNights, 1)
        XCTAssertEqual(report.calendar.futureExcluded, 1)
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("1 夜在 90 天窗口外"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("1 夜记录时间在未来"))
    }

    func testEfficiencyWeekday() {
        // 周一 480/540=88.9%、周二 420/480=87.5%、周三 540/600=90.0%、
        // 周四 450/500=90.0%、周五 510/600=85.0%、周六 600/630=95.2%、
        // 周日 570/600=95.0%；最高周六、最低周五，
        // 相差 10.2 个百分点（未四舍五入值相减）。
        var samples: [SleepInterval] = []
        samples += gappedNight(day: 14, asleep: 480, span: 540)
        samples += gappedNight(day: 15, asleep: 420, span: 480)
        samples += gappedNight(day: 16, asleep: 540, span: 600)
        samples += gappedNight(day: 17, asleep: 450, span: 500)
        samples += gappedNight(day: 11, asleep: 510, span: 600)
        samples += gappedNight(day: 12, asleep: 600, span: 630)
        samples += gappedNight(day: 13, asleep: 570, span: 600)
        let report = SleepDeepeningPhase13.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.calendar.groups.map(\.nights),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(report.calendar.groups[0].medianEfficiency ?? -1,
                       480.0 / 540.0, accuracy: 0.001)
        XCTAssertEqual(report.calendar.groups[5].medianEfficiency ?? -1,
                       600.0 / 630.0, accuracy: 0.001)
        XCTAssertTrue(report.calendar.groups[0].efficiencyLineText.contains("效率中位约 88.9%"))
        XCTAssertTrue(report.calendar.groups[5].efficiencyLineText.contains("效率中位约 95.2%"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains(
            "效率中位最高的是周六、最低的是周五"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains("相差 10.2 个百分点"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains("不是卧床效率"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains("不判断哪天睡得更好"))
    }

    func testWeekdayBoundaries() {
        // 周五 12/11、周六 12/12、周日 12/13、周一 12/14 醒来
        // 分别归周五、周六、周日、周一组（周五夜睡到周六醒来归周六组）；
        // 周二至周四缺组逐天点名。
        var samples: [SleepInterval] = []
        samples += night(day: 11)
        samples += night(day: 12)
        samples += night(day: 13)
        samples += night(day: 14)
        let report = SleepDeepeningPhase13.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.calendar.groups.map(\.nights),
                       [1, 0, 0, 0, 1, 1, 1])
        XCTAssertTrue(report.calendar.durationSummaryLine.contains(
            "周二、周三、周四暂无记录"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains(
            "不代表那几天作息正常或异常"))
        // 窗口首日 9/19（周六）醒来计入周六组，9/18 在窗口外。
        let firstDay = SleepDeepeningPhase13.evaluate(
            night(day: 19, month: 9) + night(day: 18, month: 9),
            endingAt: now, calendar: calendar)
        XCTAssertEqual(firstDay.calendar.groups.map(\.nights),
                       [0, 0, 0, 0, 0, 1, 0])
        XCTAssertEqual(firstDay.calendar.outsideWindowNights, 1)
    }

    func testEmptyOnlyMondayAndOnlyToday() {
        let empty = SleepDeepeningPhase13.evaluate(
            [], endingAt: now, calendar: calendar)
        XCTAssertEqual(empty.calendar.totalNights, 0)
        XCTAssertEqual(empty.calendar.groups.map(\.nights),
                       [0, 0, 0, 0, 0, 0, 0])
        XCTAssertNil(empty.calendar.groups[0].share)
        XCTAssertNil(empty.calendar.groups[0].medianMinutes)
        XCTAssertNil(empty.calendar.groups[0].medianEfficiency)
        XCTAssertTrue(empty.calendar.durationSummaryLine.contains("时长星期几暂不能判断"))
        XCTAssertTrue(empty.calendar.efficiencySummaryLine.contains("效率星期几暂不能判断"))
        XCTAssertTrue(empty.calendar.durationSummaryLine.contains("没有记录不等于没睡好"))
        // 只有周一醒来：周二至周日缺组点名，不报最高最低相差。
        let mondayOnly = SleepDeepeningPhase13.evaluate(
            night(day: 14), endingAt: now, calendar: calendar)
        XCTAssertEqual(mondayOnly.calendar.groups.map(\.nights),
                       [1, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(mondayOnly.calendar.groups[1].durationLineText.contains("没有记录到主睡眠"))
        XCTAssertTrue(mondayOnly.calendar.durationSummaryLine.contains(
            "周二、周三、周四、周五、周六、周日暂无记录"))
        XCTAssertFalse(mondayOnly.calendar.durationSummaryLine.contains("相差约"))
        // 只有今天醒来：未算完整日，仍为空态。
        let todayOnly = SleepDeepeningPhase13.evaluate(
            night(day: 18), endingAt: now, calendar: calendar)
        XCTAssertEqual(todayOnly.calendar.totalNights, 0)
        XCTAssertEqual(todayOnly.calendar.futureExcluded, 0)
    }
}
