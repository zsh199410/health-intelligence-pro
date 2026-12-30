import XCTest
@testable import HealthCore

final class SleepDeepeningPhase7Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午；本周自周一 12 月 14 日起，
    /// 8 个完整周自周一 10 月 19 日起（星期已用 date 核）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }
    /// 主睡眠一夜：醒来日 6:00 醒，睡着 minutes 分钟（单段，效率 100%）。
    private func night(month: Int, day: Int, minutes: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 6))!
        return [SleepInterval(
            start: end.addingTimeInterval(TimeInterval(-minutes * 60)),
            end: end, stage: .core)]
    }
    /// 两段主睡眠：睡着 asleep 分钟、首末跨度 span 分钟（中间清醒间隔
    /// 须 <2 小时才归一夜，与五、六期口径一致）。
    private func splitNight(month: Int, day: Int,
                            asleep: Int, span: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 6))!
        let start = end.addingTimeInterval(TimeInterval(-span * 60))
        let first = asleep / 2, second = asleep - first
        return [
            SleepInterval(start: start,
                          end: start.addingTimeInterval(TimeInterval(first * 60)),
                          stage: .core),
            SleepInterval(start: end.addingTimeInterval(TimeInterval(-second * 60)),
                          end: end, stage: .core),
        ]
    }

    func testDurationWeeklyCalendar() {
        var samples: [SleepInterval] = []
        // 此前 4 周（10/19、10/26、11/2、11/9 那周）每周周一、周二醒来
        // 各 420 分，共 8 夜；近 4 周（11/16、11/23、11/30、12/7 那周）
        // 每周 2 夜 480 分，唯 12/7 那周周六醒来 540 分，共 8 夜。
        // 本周至今周二、周三醒来各 450 分；10/18 窗口外 1 夜、
        // 今天醒来不进完整日、未来 1 夜排除。
        for (month, day) in [(10, 19), (10, 20), (10, 26), (10, 27),
                             (11, 2), (11, 3), (11, 9), (11, 10)] {
            samples += night(month: month, day: day, minutes: 420)
        }
        for (month, day) in [(11, 16), (11, 17), (11, 23), (11, 24),
                             (11, 30), (12, 1), (12, 7)] {
            samples += night(month: month, day: day, minutes: 480)
        }
        samples += night(month: 12, day: 12, minutes: 540) // 周六醒来
        samples += night(month: 12, day: 15, minutes: 450)
        samples += night(month: 12, day: 16, minutes: 450)
        samples += night(month: 10, day: 18, minutes: 420)
        samples += night(month: 12, day: 18, minutes: 480)
        samples += night(month: 12, day: 25, minutes: 480)
        let calendar7 = SleepDeepeningPhase7.evaluate(
            samples, endingAt: now, calendar: calendar).durationCalendar
        XCTAssertEqual(calendar7.weeks.map(\.nights), [2, 2, 2, 2, 2, 2, 2, 2, 2])
        XCTAssertEqual(calendar7.weeks.first?.label, "10月19日那周")
        XCTAssertEqual(calendar7.weeks.last?.label, "本周至今")
        XCTAssertEqual(calendar7.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(calendar7.weeks.first?.medianMinutes ?? -1, 420, accuracy: 0.001)
        XCTAssertNil(calendar7.weeks.first?.weekendMedianMinutes)
        // 12/7 那周：整周中位 (480+540)/2=510，工作日 480、周末 540。
        XCTAssertEqual(calendar7.weeks[7].medianMinutes ?? -1, 510, accuracy: 0.001)
        XCTAssertEqual(calendar7.weeks[7].weekdayMedianMinutes ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar7.weeks[7].weekendMedianMinutes ?? -1, 540, accuracy: 0.001)
        XCTAssertTrue(calendar7.weeks[7].lineText.contains("工作日醒来中位 8 小时 0 分钟"))
        XCTAssertTrue(calendar7.weeks[7].lineText.contains("周末醒来中位 9 小时 0 分钟"))
        XCTAssertEqual(calendar7.recentMedianMinutes ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar7.priorMedianMinutes ?? -1, 420, accuracy: 0.001)
        XCTAssertEqual(calendar7.outsideWindowNights, 1)
        XCTAssertEqual(calendar7.futureExcluded, 1)
        XCTAssertTrue(calendar7.summaryLine.contains("长约 60 分钟"))
        XCTAssertTrue(calendar7.summaryLine.contains("本周至今只含截至昨日的醒来日"))
        XCTAssertTrue(calendar7.summaryLine.contains("1 夜在 9 周窗口外"))
        XCTAssertTrue(calendar7.summaryLine.contains("1 夜记录时间在未来"))
    }

    func testEfficiencyWeeklySplitCalendar() {
        var samples: [SleepInterval] = []
        // 此前 4 周每周 2 夜 384/480=80%（清醒间隔 96 分钟）；
        // 近 4 周每周 2 夜 432/480=90%（间隔 48 分钟），唯 12/7 那周
        // 周六醒来 384/480=80%；本周至今 1 夜 408/480=85%（间隔 72 分钟）。
        for (month, day) in [(10, 19), (10, 20), (10, 26), (10, 27),
                             (11, 2), (11, 3), (11, 9), (11, 10)] {
            samples += splitNight(month: month, day: day, asleep: 384, span: 480)
        }
        for (month, day) in [(11, 16), (11, 17), (11, 23), (11, 24),
                             (11, 30), (12, 1), (12, 7)] {
            samples += splitNight(month: month, day: day, asleep: 432, span: 480)
        }
        samples += splitNight(month: 12, day: 12, asleep: 384, span: 480)
        samples += splitNight(month: 12, day: 17, asleep: 408, span: 480)
        let calendar7 = SleepDeepeningPhase7.evaluate(
            samples, endingAt: now, calendar: calendar).efficiencyCalendar
        XCTAssertEqual(calendar7.weeks.map(\.nights), [2, 2, 2, 2, 2, 2, 2, 2, 1])
        XCTAssertEqual(calendar7.weeks.first?.medianEfficiency ?? -1, 0.8, accuracy: 0.001)
        // 12/7 那周：整周中位 85%，工作日 90%、周末 80%。
        XCTAssertEqual(calendar7.weeks[7].medianEfficiency ?? -1, 0.85, accuracy: 0.001)
        XCTAssertEqual(calendar7.weeks[7].weekdayMedianEfficiency ?? -1, 0.9, accuracy: 0.001)
        XCTAssertEqual(calendar7.weeks[7].weekendMedianEfficiency ?? -1, 0.8, accuracy: 0.001)
        XCTAssertTrue(calendar7.weeks[7].lineText.contains("效率中位约 85%"))
        XCTAssertTrue(calendar7.weeks[7].lineText.contains("周末醒来中位 80%"))
        XCTAssertEqual(calendar7.recentMedian ?? -1, 0.9, accuracy: 0.001)
        XCTAssertEqual(calendar7.priorMedian ?? -1, 0.8, accuracy: 0.001)
        XCTAssertTrue(calendar7.summaryLine.contains("高约 10.0 个百分点"))
        XCTAssertTrue(calendar7.summaryLine.contains("不是卧床效率"))
        XCTAssertTrue(calendar7.summaryLine.contains("本周至今不与整周比"))
    }

    func testWeekBoundariesAndInsufficient() {
        var samples: [SleepInterval] = []
        // 10/18 窗口外、10/19 首个完整周、12/13 周日醒来属最后完整周
        // （周末）、12/14 周一醒来属本周至今、今天不进、12/19 未来排除。
        samples += night(month: 10, day: 18, minutes: 420)
        samples += night(month: 10, day: 19, minutes: 420)
        samples += night(month: 12, day: 13, minutes: 480)
        samples += night(month: 12, day: 14, minutes: 450)
        samples += night(month: 12, day: 18, minutes: 480)
        samples += night(month: 12, day: 19, minutes: 480)
        let report = SleepDeepeningPhase7.evaluate(samples, endingAt: now,
                                                   calendar: calendar)
        XCTAssertEqual(report.durationCalendar.weeks.map(\.nights),
                       [1, 0, 0, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(report.durationCalendar.outsideWindowNights, 1)
        XCTAssertEqual(report.durationCalendar.futureExcluded, 1)
        XCTAssertNil(report.durationCalendar.weeks[1].medianMinutes)
        XCTAssertTrue(report.durationCalendar.weeks[1].lineText.contains("没有记录到主睡眠"))
        XCTAssertNil(report.durationCalendar.weeks[7].weekdayMedianMinutes)
        XCTAssertEqual(report.durationCalendar.weeks[7].weekendMedianMinutes ?? -1,
                       480, accuracy: 0.001)
        XCTAssertNil(report.durationCalendar.recentMedianMinutes)
        XCTAssertNil(report.efficiencyCalendar.recentMedian)
        XCTAssertTrue(report.durationCalendar.summaryLine.contains("各满 8 夜才比较时长"))
        XCTAssertTrue(report.efficiencyCalendar.summaryLine.contains("各满 8 夜才比较睡眠效率"))
    }

    func testEmptyAndTodayOnly() {
        let empty = SleepDeepeningPhase7.evaluate([], endingAt: now,
                                                  calendar: calendar)
        XCTAssertEqual(empty.durationCalendar.weeks.map(\.nights),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(empty.efficiencyCalendar.weeks.count, 9)
        XCTAssertNil(empty.durationCalendar.weeks.first?.medianMinutes)
        XCTAssertTrue(empty.durationCalendar.summaryLine.contains("记录不足不硬算"))
        XCTAssertTrue(empty.durationCalendar.summaryLine.contains("没有记录不等于没睡好"))

        // 只有今天醒来一夜：未算完整日，不进周历也不算未来。
        let todayOnly = SleepDeepeningPhase7.evaluate(
            night(month: 12, day: 18, minutes: 480), endingAt: now,
            calendar: calendar)
        XCTAssertEqual(todayOnly.durationCalendar.weeks.map(\.nights),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(todayOnly.durationCalendar.futureExcluded, 0)
        XCTAssertEqual(todayOnly.durationCalendar.outsideWindowNights, 0)
    }
}
