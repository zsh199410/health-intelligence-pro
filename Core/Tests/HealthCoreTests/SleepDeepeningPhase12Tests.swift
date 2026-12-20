import XCTest
@testable import HealthCore

final class SleepDeepeningPhase12Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午（星期已用 date 核：12/12 周六、
    /// 12/13 周日、12/14 周一）；近 90 个完整日按醒来日为
    /// 2026-09-19（周六）至 12-17。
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

    func testDurationWeekdayWeekendDistribution() {
        // 工作日醒来 3 夜：周一 12/14 睡 480、周二 12/15 睡 420、
        // 周三 12/16 睡 540，中位 480；周末醒来 2 夜：周六 12/12
        // 睡 600、周日 12/13 睡 540，中位 570；相差 90 分钟。
        // 9/18 窗口外、今天醒来不进完整日、未来排除。
        var samples: [SleepInterval] = []
        samples += night(day: 14, minutes: 480)
        samples += night(day: 15, minutes: 420)
        samples += night(day: 16, minutes: 540)
        samples += night(day: 12, minutes: 600)
        samples += night(day: 13, minutes: 540)
        samples += night(day: 18, month: 9)
        samples += night(day: 18)
        samples += night(day: 25)
        let report = SleepDeepeningPhase12.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.calendar.groups.map(\.nights), [3, 2])
        XCTAssertEqual(report.calendar.totalNights, 5)
        XCTAssertEqual(report.calendar.groups[0].share ?? -1, 0.6, accuracy: 0.001)
        XCTAssertEqual(report.calendar.groups[0].medianMinutes ?? -1, 480,
                       accuracy: 0.001)
        XCTAssertEqual(report.calendar.groups[1].medianMinutes ?? -1, 570,
                       accuracy: 0.001)
        XCTAssertTrue(report.calendar.groups[0].durationLineText.contains("占 60.0%"))
        XCTAssertTrue(report.calendar.groups[0].durationLineText.contains("8 小时 0 分钟"))
        XCTAssertTrue(report.calendar.groups[1].durationLineText.contains("周末醒来：2 夜"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("近 90 个完整日共 5 夜"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("节假日和调休不识别"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("相差约 1 小时 30 分钟"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("不判断哪组睡得更好"))
        XCTAssertEqual(report.calendar.outsideWindowNights, 1)
        XCTAssertEqual(report.calendar.futureExcluded, 1)
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("1 夜在 90 天窗口外"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("1 夜记录时间在未来"))
    }

    func testEfficiencyWeekdayWeekend() {
        // 工作日：周一睡着 480/跨度 540=88.9%、周二 420/480=87.5%，
        // 中位 88.2%；周末：周六 600/630=95.2%、周日 540/600=90.0%，
        // 中位 92.6%；相差 4.4 个百分点（未四舍五入值相减）。
        var samples: [SleepInterval] = []
        samples += gappedNight(day: 14, asleep: 480, span: 540)
        samples += gappedNight(day: 15, asleep: 420, span: 480)
        samples += gappedNight(day: 12, asleep: 600, span: 630)
        samples += gappedNight(day: 13, asleep: 540, span: 600)
        let report = SleepDeepeningPhase12.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.calendar.groups.map(\.nights), [2, 2])
        XCTAssertEqual(report.calendar.groups[0].medianEfficiency ?? -1,
                       (480.0 / 540.0 + 420.0 / 480.0) / 2, accuracy: 0.001)
        XCTAssertEqual(report.calendar.groups[1].medianEfficiency ?? -1,
                       (600.0 / 630.0 + 540.0 / 600.0) / 2, accuracy: 0.001)
        XCTAssertTrue(report.calendar.groups[0].efficiencyLineText.contains("效率中位约 88.2%"))
        XCTAssertTrue(report.calendar.groups[1].efficiencyLineText.contains("效率中位约 92.6%"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains("相差 4.4 个百分点"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains("不是卧床效率"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains("不判断哪组睡得更好"))
    }

    func testWeekdayWeekendBoundaries() {
        // 周五 12/11、周一 12/14 醒来算工作日；周六 12/12、
        // 周日 12/13 醒来算周末（周五夜睡到周六醒来归周末组）。
        var samples: [SleepInterval] = []
        samples += night(day: 11)
        samples += night(day: 12)
        samples += night(day: 13)
        samples += night(day: 14)
        let report = SleepDeepeningPhase12.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.calendar.groups.map(\.nights), [2, 2])
        XCTAssertEqual(report.calendar.groups.map(\.label), ["工作日醒来", "周末醒来"])
        // 窗口首日 9/19（周六）醒来计入周末组，9/18 在窗口外。
        let firstDay = SleepDeepeningPhase12.evaluate(
            night(day: 19, month: 9) + night(day: 18, month: 9),
            endingAt: now, calendar: calendar)
        XCTAssertEqual(firstDay.calendar.groups.map(\.nights), [0, 1])
        XCTAssertEqual(firstDay.calendar.outsideWindowNights, 1)
    }

    func testEmptyOnlyWeekdayAndOnlyToday() {
        let empty = SleepDeepeningPhase12.evaluate(
            [], endingAt: now, calendar: calendar)
        XCTAssertEqual(empty.calendar.totalNights, 0)
        XCTAssertEqual(empty.calendar.groups.map(\.nights), [0, 0])
        XCTAssertNil(empty.calendar.groups[0].share)
        XCTAssertNil(empty.calendar.groups[0].medianMinutes)
        XCTAssertNil(empty.calendar.groups[0].medianEfficiency)
        XCTAssertTrue(empty.calendar.durationSummaryLine.contains("时长工作日周末暂不能判断"))
        XCTAssertTrue(empty.calendar.efficiencySummaryLine.contains("效率工作日周末暂不能判断"))
        XCTAssertTrue(empty.calendar.durationSummaryLine.contains("没有记录不等于没睡好"))
        // 只有工作日醒来：周末缺组点名，不报相差。
        let weekdayOnly = SleepDeepeningPhase12.evaluate(
            night(day: 14), endingAt: now, calendar: calendar)
        XCTAssertEqual(weekdayOnly.calendar.groups.map(\.nights), [1, 0])
        XCTAssertTrue(weekdayOnly.calendar.groups[1].durationLineText.contains("没有记录到主睡眠"))
        XCTAssertTrue(weekdayOnly.calendar.durationSummaryLine.contains("周末暂无记录"))
        XCTAssertTrue(weekdayOnly.calendar.durationSummaryLine.contains(
            "不代表那几天作息正常或异常"))
        XCTAssertFalse(weekdayOnly.calendar.durationSummaryLine.contains("相差约"))
        // 只有今天醒来：未算完整日，仍为空态。
        let todayOnly = SleepDeepeningPhase12.evaluate(
            night(day: 18), endingAt: now, calendar: calendar)
        XCTAssertEqual(todayOnly.calendar.totalNights, 0)
        XCTAssertEqual(todayOnly.calendar.futureExcluded, 0)
    }
}
