import XCTest
@testable import HealthCore

final class SleepDeepeningPhase4Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午；近 28 个完整醒来日为 11-20…12-17。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }
    /// 主睡眠一夜：醒来日 wakeHour 点醒，睡着 420 分钟。
    private func night(wakeMonth: Int, wakeDay: Int, wakeHour: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: wakeMonth, day: wakeDay, hour: wakeHour))!
        return [SleepInterval(
            start: end.addingTimeInterval(-420 * 60), end: end, stage: .core)]
    }
    private func nap(month: Int, day: Int, hour: Int, minute: Int = 0,
                     minutes: Int) -> [SleepInterval] {
        let start = calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: hour, minute: minute))!
        return [SleepInterval(
            start: start, end: start.addingTimeInterval(TimeInterval(minutes * 60)),
            stage: .core)]
    }

    func testWakeRegularityAndWeekendLater() {
        // 醒来日 12-04…12-17 共 14 夜：工作日 10 夜 6:00 醒，
        // 周末（12-05/06、12-12/13）4 夜 7:00 醒。
        var samples: [SleepInterval] = []
        for day in 4...17 {
            let weekend = [5, 6, 12, 13].contains(day)
            samples += night(wakeMonth: 12, wakeDay: day, wakeHour: weekend ? 7 : 6)
        }
        let report = SleepDeepeningPhase4.evaluate(samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.nights, 14)
        XCTAssertEqual(report.typicalWake ?? -1, 360, accuracy: 0.001)
        // 四分位距：p75 在 360 与 420 之间 3/4 处 = 405，p25 = 360，差 45 分
        XCTAssertEqual(report.wakeIQR ?? -1, 45, accuracy: 0.001)
        XCTAssertEqual(report.withinThirtyShare ?? -1, 10.0 / 14.0, accuracy: 0.001)
        XCTAssertEqual(report.weekendWakeNights, 4)
        XCTAssertEqual(report.weekdayWakeNights, 10)
        XCTAssertEqual(report.weekendWakeShiftMinutes ?? -1, 60, accuracy: 0.001)
        XCTAssertTrue(report.wakeLine.contains("典型醒来约 06:00"))
        XCTAssertTrue(report.wakeLine.contains("有波动"))
        XCTAssertTrue(report.wakeLine.contains("平均晚约 60 分钟"))
        XCTAssertEqual(report.napCount, 0)
        XCTAssertTrue(report.napLine.contains("没记到不等于没午睡"))
    }

    func testNapPattern() {
        var samples: [SleepInterval] = []
        for day in 8...14 {
            samples += night(wakeMonth: 12, wakeDay: day, wakeHour: 6)
        }
        // 午睡 4 次：11-25 13:00/45 分（前段），12-10 13:00/60、
        // 12-11 13:30/90、12-15 12:30/30（近段）。
        samples += nap(month: 11, day: 25, hour: 13, minutes: 45)
        samples += nap(month: 12, day: 10, hour: 13, minutes: 60)
        samples += nap(month: 12, day: 11, hour: 13, minute: 30, minutes: 90)
        samples += nap(month: 12, day: 15, hour: 12, minute: 30, minutes: 30)
        let report = SleepDeepeningPhase4.evaluate(samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.nights, 7)
        XCTAssertEqual(report.napCount, 4)
        XCTAssertEqual(report.napDays, 4)
        // 时长 30/45/60/90 中位 52.5 分；开始 12:30/13:00/13:00/13:30 中位 13:00
        XCTAssertEqual(report.napMedianMinutes ?? -1, 52.5, accuracy: 0.001)
        XCTAssertEqual(report.typicalNapStart ?? -1, 780, accuracy: 0.001)
        XCTAssertEqual(report.recentNapCount, 3)
        XCTAssertEqual(report.priorNapCount, 1)
        XCTAssertTrue(report.napLine.contains("记录午睡 4 次、4 天有午睡"))
        XCTAssertTrue(report.napLine.contains("典型开始约 13:00"))
        XCTAssertTrue(report.napLine.contains("近两周 3 次、再前两周 1 次"))
    }

    func testNapExclusions() {
        var samples: [SleepInterval] = []
        for day in 8...14 {
            samples += night(wakeMonth: 12, wakeDay: day, wakeHour: 6)
        }
        samples += nap(month: 12, day: 10, hour: 13, minutes: 60)   // 计入
        samples += nap(month: 12, day: 11, hour: 13, minutes: 10)   // <15 分排除
        samples += nap(month: 12, day: 12, hour: 13, minutes: 200)  // ≥180 分排除
        samples += nap(month: 12, day: 13, hour: 8, minutes: 60)    // 9:00 前开始排除
        samples += nap(month: 12, day: 18, hour: 10, minutes: 60)   // 今天未完整排除
        let report = SleepDeepeningPhase4.evaluate(samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.nights, 7)
        XCTAssertEqual(report.napCount, 1)
        XCTAssertEqual(report.napMedianMinutes ?? -1, 60, accuracy: 0.001)
        XCTAssertNil(report.typicalNapStart) // <3 次不给典型开始
    }

    func testInsufficientAndEmpty() {
        var samples: [SleepInterval] = []
        for day in 15...17 {
            samples += night(wakeMonth: 12, wakeDay: day, wakeHour: 6)
        }
        let report = SleepDeepeningPhase4.evaluate(samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.nights, 3)
        XCTAssertNil(report.typicalWake)
        XCTAssertTrue(report.wakeLine.contains("满 7 夜才看醒来规律"))

        let empty = SleepDeepeningPhase4.evaluate([], endingAt: now, calendar: calendar)
        XCTAssertEqual(empty.nights, 0)
        XCTAssertEqual(empty.napCount, 0)
        XCTAssertTrue(empty.wakeLine.contains("记录主睡眠 0 夜"))
        XCTAssertTrue(empty.napLine.contains("没有记录到午睡"))
    }
}
