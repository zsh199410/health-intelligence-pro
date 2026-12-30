import XCTest
@testable import HealthCore

final class SleepDeepeningPhase11Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午（星期已用 date 核）；近 90 个完整日
    /// 按醒来日为 2026-09-19 至 12-17。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }
    /// 主睡眠一夜：指定醒来时刻，睡着 minutes 分钟（单段）。
    private func night(day: Int, wakeHour: Int, wakeMinute: Int = 0,
                       minutes: Int = 480, month: Int = 12) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: month, day: day,
            hour: wakeHour, minute: wakeMinute))!
        return [SleepInterval(
            start: end.addingTimeInterval(TimeInterval(-minutes * 60)),
            end: end, stage: .core)]
    }

    func testOnsetAndWakeDaypartDistribution() {
        // 6 夜各 480 分钟：醒来 12/17 06:00（22:00 入睡）、
        // 12/16 07:00（23:00）、12/15 08:00（00:00）、
        // 12/14 10:00（02:00）、12/13 04:00（前日 20:00）、
        // 12/12 05:30（前日 21:30）。
        // 入睡四段 [2,2,1,1]，醒来四段 [2,2,1,1]。
        // 9/18 醒来在 90 天窗口外、今天醒来不进完整日、未来排除。
        var samples: [SleepInterval] = []
        samples += night(day: 17, wakeHour: 6)
        samples += night(day: 16, wakeHour: 7)
        samples += night(day: 15, wakeHour: 8)
        samples += night(day: 14, wakeHour: 10)
        samples += night(day: 13, wakeHour: 4)
        samples += night(day: 12, wakeHour: 5, wakeMinute: 30)
        samples += night(day: 18, wakeHour: 6, month: 9)
        samples += night(day: 18, wakeHour: 6)
        samples += night(day: 25, wakeHour: 6)
        let report = SleepDeepeningPhase11.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.onsetCalendar.bands.map(\.nights), [2, 2, 1, 1])
        XCTAssertEqual(report.wakeCalendar.bands.map(\.nights), [2, 2, 1, 1])
        XCTAssertEqual(report.onsetCalendar.totalNights, 6)
        XCTAssertEqual(report.onsetCalendar.bands[0].share ?? -1, 2.0 / 6.0,
                       accuracy: 0.001)
        XCTAssertEqual(report.onsetCalendar.bands[0].medianMinutes ?? -1, 480,
                       accuracy: 0.001)
        XCTAssertTrue(report.onsetCalendar.bands[0].lineText.contains("占 33.3%"))
        XCTAssertTrue(report.onsetCalendar.bands[0].lineText.contains("8 小时 0 分钟"))
        XCTAssertTrue(report.wakeCalendar.bands[3].lineText.contains("18 点至次日 5 点醒来：1 夜"))
        XCTAssertEqual(report.onsetCalendar.outsideWindowNights, 1)
        XCTAssertEqual(report.onsetCalendar.futureExcluded, 1)
        XCTAssertTrue(report.onsetCalendar.summaryLine.contains("近 90 个完整日共 6 夜"))
        XCTAssertTrue(report.onsetCalendar.summaryLine.contains("不判断早睡晚睡好坏"))
        XCTAssertTrue(report.wakeCalendar.summaryLine.contains("不判断早起晚起好坏"))
        XCTAssertTrue(report.onsetCalendar.summaryLine.contains("1 夜在 90 天窗口外"))
        XCTAssertTrue(report.onsetCalendar.summaryLine.contains("1 夜记录时间在未来"))
    }

    func testDaypartBoundaries() {
        // 入睡边界各 480 分钟：醒来 05:00（21:00 入睡）、07:00
        // （23:00）、09:00（01:00）、13:00（05:00），四段各 1 夜。
        var onset: [SleepInterval] = []
        onset += night(day: 17, wakeHour: 5)
        onset += night(day: 16, wakeHour: 7)
        onset += night(day: 15, wakeHour: 9)
        onset += night(day: 14, wakeHour: 13)
        let onsetReport = SleepDeepeningPhase11.evaluate(
            onset, endingAt: now, calendar: calendar)
        XCTAssertEqual(onsetReport.onsetCalendar.bands.map(\.nights), [1, 1, 1, 1])
        // 醒来边界：05:00、07:00、09:00、18:00，四段各 1 夜。
        var wake: [SleepInterval] = []
        wake += night(day: 17, wakeHour: 5)
        wake += night(day: 16, wakeHour: 7)
        wake += night(day: 15, wakeHour: 9)
        wake += night(day: 14, wakeHour: 18)
        let wakeReport = SleepDeepeningPhase11.evaluate(
            wake, endingAt: now, calendar: calendar)
        XCTAssertEqual(wakeReport.wakeCalendar.bands.map(\.nights), [1, 1, 1, 1])
        // 窗口首日 9/19 醒来计入。
        let firstDay = SleepDeepeningPhase11.evaluate(
            night(day: 19, wakeHour: 6, month: 9),
            endingAt: now, calendar: calendar)
        XCTAssertEqual(firstDay.onsetCalendar.totalNights, 1)
        XCTAssertEqual(firstDay.onsetCalendar.outsideWindowNights, 0)
    }

    func testMedianAndMissingBandsNamed() {
        // 两夜同在 21–23 点入睡：12/17 06:30 醒睡 480 分（22:30
        // 入睡）、12/16 07:00 醒睡 540 分（22:00 入睡），
        // 入睡段时长中位 (480+540)/2=510 分钟；其余三段缺段点名。
        var samples: [SleepInterval] = []
        samples += night(day: 17, wakeHour: 6, wakeMinute: 30, minutes: 480)
        samples += night(day: 16, wakeHour: 7, minutes: 540)
        let report = SleepDeepeningPhase11.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.onsetCalendar.bands.map(\.nights), [2, 0, 0, 0])
        XCTAssertEqual(report.onsetCalendar.bands[0].medianMinutes ?? -1, 510,
                       accuracy: 0.001)
        XCTAssertTrue(report.onsetCalendar.bands[0].lineText.contains("占 100.0%"))
        XCTAssertTrue(report.onsetCalendar.bands[0].lineText.contains("8 小时 30 分钟"))
        XCTAssertNil(report.onsetCalendar.bands[1].medianMinutes)
        XCTAssertTrue(report.onsetCalendar.bands[1].lineText.contains("没有记录到主睡眠"))
        XCTAssertTrue(report.onsetCalendar.summaryLine.contains(
            "23–1 点入睡、1–5 点入睡、5–21 点入睡（白天至傍晚）暂无记录"))
        XCTAssertTrue(report.onsetCalendar.summaryLine.contains(
            "不代表那个时段作息正常或异常"))
        // 醒来分属 5–7 点与 7–9 点两段。
        XCTAssertEqual(report.wakeCalendar.bands.map(\.nights), [1, 1, 0, 0])
    }

    func testEmptyAndOnlyToday() {
        let empty = SleepDeepeningPhase11.evaluate(
            [], endingAt: now, calendar: calendar)
        XCTAssertEqual(empty.onsetCalendar.totalNights, 0)
        XCTAssertEqual(empty.onsetCalendar.bands.map(\.nights), [0, 0, 0, 0])
        XCTAssertNil(empty.onsetCalendar.bands[0].share)
        XCTAssertTrue(empty.onsetCalendar.summaryLine.contains("入睡时段暂不能判断"))
        XCTAssertTrue(empty.wakeCalendar.summaryLine.contains("醒来时段暂不能判断"))
        XCTAssertTrue(empty.onsetCalendar.summaryLine.contains("没有记录不等于没睡好"))
        // 只有今天醒来：未算完整日，仍为空态。
        let todayOnly = SleepDeepeningPhase11.evaluate(
            night(day: 18, wakeHour: 6), endingAt: now, calendar: calendar)
        XCTAssertEqual(todayOnly.onsetCalendar.totalNights, 0)
        XCTAssertEqual(todayOnly.onsetCalendar.futureExcluded, 0)
    }
}
