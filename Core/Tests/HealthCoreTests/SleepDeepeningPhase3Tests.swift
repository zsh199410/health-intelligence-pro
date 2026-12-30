import XCTest
@testable import HealthCore

final class SleepDeepeningPhase3Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周四 2026-12-17 中午；近 28 个完整醒来日为 11-19…12-16。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
    }
    /// 一夜：入睡时刻起睡 asleep 分钟，清醒 awake 分钟夹在中间。
    private func night(onsetMonth: Int, onsetDay: Int, hour: Int, minute: Int = 0,
                       asleep: Int = 420, awake: Int = 30) -> [SleepInterval] {
        let start = calendar.date(from: DateComponents(
            year: 2026, month: onsetMonth, day: onsetDay, hour: hour, minute: minute))!
        let firstHalf = asleep / 2
        var segments = [SleepInterval(
            start: start,
            end: start.addingTimeInterval(TimeInterval(firstHalf * 60)), stage: .core)]
        var cursor = segments[0].end
        if awake > 0 {
            segments.append(SleepInterval(
                start: cursor,
                end: cursor.addingTimeInterval(TimeInterval(awake * 60)), stage: .awake))
            cursor = segments[1].end
        }
        segments.append(SleepInterval(
            start: cursor,
            end: cursor.addingTimeInterval(TimeInterval((asleep - firstHalf) * 60)),
            stage: .deep))
        return segments
    }

    func testRegularityAndEfficiencyTrend() {
        // 前 14 夜（晚 11-18…12-01）22:00 入睡、清醒 60 分；
        // 近 14 夜（晚 12-02…12-15）23:00 入睡、清醒 30 分；每夜睡着 420 分。
        var samples: [SleepInterval] = []
        for offset in 0..<14 {
            let evening = calendar.date(byAdding: .day, value: offset,
                                        to: calendar.date(from: DateComponents(
                                            year: 2026, month: 11, day: 18))!)!
            let parts = calendar.dateComponents([.month, .day], from: evening)
            samples += night(onsetMonth: parts.month!, onsetDay: parts.day!,
                             hour: 22, awake: 60)
        }
        for day in 2...15 {
            samples += night(onsetMonth: 12, onsetDay: day, hour: 23, awake: 30)
        }
        let report = SleepDeepeningPhase3.evaluate(samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.nights, 28)
        // 入睡一半 22:00 一半 23:00：典型 22:30，四分位距 60 分，±30 分内 100%
        XCTAssertEqual(report.typicalOnset ?? -1, 1350, accuracy: 0.001)
        XCTAssertEqual(report.onsetIQR ?? -1, 60, accuracy: 0.001)
        XCTAssertEqual(report.withinThirtyShare ?? -1, 1.0, accuracy: 0.001)
        XCTAssertTrue(report.regularityLine.contains("典型入睡约 22:30"))
        XCTAssertTrue(report.regularityLine.contains("有波动"))
        // 效率近 420/450=93.3%，前 420/480=87.5%，差约 5.8 个百分点
        XCTAssertEqual(report.recentEfficiency ?? -1, 420.0 / 450.0, accuracy: 0.001)
        XCTAssertEqual(report.priorEfficiency ?? -1, 420.0 / 480.0, accuracy: 0.001)
        XCTAssertEqual(report.recentAwakeMedianMinutes ?? -1, 30, accuracy: 0.001)
        XCTAssertTrue(report.efficiencyLine.contains("近两周睡眠效率中位 93%"))
        XCTAssertTrue(report.efficiencyLine.contains("高约 5.8 个百分点"))
    }

    func testWeekendEveLater() {
        // 平日晚（周一至周四）8 夜 22:30 入睡；周末前夜（周五/周六晚）4 夜 23:30。
        var samples: [SleepInterval] = []
        for (month, day) in [(11, 23), (11, 24), (11, 25), (11, 26),
                             (11, 30), (12, 1), (12, 2), (12, 3)] {
            samples += night(onsetMonth: month, onsetDay: day, hour: 22, minute: 30, awake: 0)
        }
        for (month, day) in [(11, 20), (11, 27), (11, 21), (11, 28)] {
            samples += night(onsetMonth: month, onsetDay: day, hour: 23, minute: 30, awake: 0)
        }
        let report = SleepDeepeningPhase3.evaluate(samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.nights, 12)
        XCTAssertEqual(report.weekendEveNights, 4)
        XCTAssertEqual(report.weekdayEveNights, 8)
        XCTAssertEqual(report.weekendEveShiftMinutes ?? -1, 60, accuracy: 0.001)
        XCTAssertTrue(report.regularityLine.contains("平均晚睡约 60 分钟"))
    }

    func testInsufficientAndEmpty() {
        var samples: [SleepInterval] = []
        for day in 12...14 {
            samples += night(onsetMonth: 12, onsetDay: day, hour: 23)
        }
        let report = SleepDeepeningPhase3.evaluate(samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.nights, 3)
        XCTAssertNil(report.typicalOnset)
        XCTAssertNil(report.recentEfficiency)
        XCTAssertTrue(report.regularityLine.contains("满 7 夜才看入睡规律"))
        XCTAssertTrue(report.efficiencyLine.contains("各满 5 夜才比较睡眠效率"))

        let empty = SleepDeepeningPhase3.evaluate([], endingAt: now, calendar: calendar)
        XCTAssertEqual(empty.nights, 0)
        XCTAssertTrue(empty.regularityLine.contains("记录主睡眠 0 夜"))
    }

    func testExclusionsNapShortAndToday() {
        var samples: [SleepInterval] = []
        for day in 8...14 {
            samples += night(onsetMonth: 12, onsetDay: day, hour: 23)
        }
        // 午睡 60 分钟不替代主睡眠；今晨醒来的一夜未进完整日；120 分钟短夜排除。
        samples += night(onsetMonth: 12, onsetDay: 10, hour: 13, asleep: 60, awake: 0)
        samples += night(onsetMonth: 12, onsetDay: 16, hour: 23)
        samples += night(onsetMonth: 12, onsetDay: 7, hour: 23, asleep: 120, awake: 0)
        let report = SleepDeepeningPhase3.evaluate(samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.nights, 7)
        XCTAssertEqual(report.typicalOnset ?? -1, 1380, accuracy: 0.001)
        XCTAssertEqual(report.onsetIQR ?? -1, 0, accuracy: 0.001)
        XCTAssertTrue(report.regularityLine.contains("较规律"))
    }

    func testCrossMidnightOnset() {
        // 7 夜均凌晨 0:30 入睡：典型时刻 0:30，不被算到中午。
        var samples: [SleepInterval] = []
        for day in 9...15 {
            samples += night(onsetMonth: 12, onsetDay: day, hour: 0, minute: 30)
        }
        let report = SleepDeepeningPhase3.evaluate(samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.nights, 7)
        XCTAssertEqual(report.typicalOnset ?? -1, 30, accuracy: 0.001)
        XCTAssertTrue(report.regularityLine.contains("典型入睡约 00:30"))
    }
}
