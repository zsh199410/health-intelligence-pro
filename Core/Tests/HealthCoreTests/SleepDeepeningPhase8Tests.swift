import XCTest
@testable import HealthCore

final class SleepDeepeningPhase8Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午；6 个完整月为 6–11 月，
    /// 本月至今为 12 月（星期已用 date 核）。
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
    /// 须 <2 小时才归一夜，与五至七期口径一致）。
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

    func testDurationMonthlyCalendar() {
        var samples: [SleepInterval] = []
        // 此前 3 个月（6、7、8 月）每月 2、9、17、24 日醒来各 420 分，
        // 共 12 夜；近 3 个月（9、10 月同日各 480 分，11 月上半月
        // 480 分、下半月 540 分），共 12 夜。本月至今 12/2、12/16
        // 各 450 分；5/31 窗口外 1 夜、今天醒来不进完整日、未来 1 夜排除。
        for month in [6, 7, 8] {
            for day in [2, 9, 17, 24] {
                samples += night(month: month, day: day, minutes: 420)
            }
        }
        for month in [9, 10] {
            for day in [2, 9, 17, 24] {
                samples += night(month: month, day: day, minutes: 480)
            }
        }
        samples += night(month: 11, day: 2, minutes: 480)
        samples += night(month: 11, day: 9, minutes: 480)
        samples += night(month: 11, day: 17, minutes: 540)
        samples += night(month: 11, day: 24, minutes: 540)
        samples += night(month: 12, day: 2, minutes: 450)
        samples += night(month: 12, day: 16, minutes: 450)
        samples += night(month: 5, day: 31, minutes: 420)
        samples += night(month: 12, day: 18, minutes: 480)
        samples += night(month: 12, day: 25, minutes: 480)
        let calendar8 = SleepDeepeningPhase8.evaluate(
            samples, endingAt: now, calendar: calendar).durationCalendar
        XCTAssertEqual(calendar8.months.map(\.nights), [4, 4, 4, 4, 4, 4, 2])
        XCTAssertEqual(calendar8.months.first?.label, "2026年6月")
        XCTAssertEqual(calendar8.months.last?.label, "本月至今（2026年12月）")
        XCTAssertEqual(calendar8.months.last?.isCurrentMonth, true)
        XCTAssertEqual(calendar8.months.first?.medianMinutes ?? -1, 420, accuracy: 0.001)
        // 11 月：整月中位 (480+540)/2=510，上半月 480、下半月 540。
        XCTAssertEqual(calendar8.months[5].medianMinutes ?? -1, 510, accuracy: 0.001)
        XCTAssertEqual(calendar8.months[5].firstHalfMedianMinutes ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar8.months[5].secondHalfMedianMinutes ?? -1, 540, accuracy: 0.001)
        XCTAssertTrue(calendar8.months[5].lineText.contains("上半月醒来中位 8 小时 0 分钟"))
        XCTAssertTrue(calendar8.months[5].lineText.contains("下半月醒来中位 9 小时 0 分钟"))
        // 近 3 月合并中位：480×10、540×2，中位 480。
        XCTAssertEqual(calendar8.recentMedianMinutes ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar8.priorMedianMinutes ?? -1, 420, accuracy: 0.001)
        XCTAssertEqual(calendar8.outsideWindowNights, 1)
        XCTAssertEqual(calendar8.futureExcluded, 1)
        XCTAssertTrue(calendar8.summaryLine.contains("长约 60 分钟"))
        XCTAssertTrue(calendar8.summaryLine.contains("本月至今只含截至昨日的醒来日"))
        XCTAssertTrue(calendar8.summaryLine.contains("1 夜在 7 个月窗口外"))
        XCTAssertTrue(calendar8.summaryLine.contains("1 夜记录时间在未来"))
    }

    func testEfficiencyMonthlySplitCalendar() {
        var samples: [SleepInterval] = []
        // 此前 3 个月每月 4 夜 384/480=80%（清醒间隔 96 分钟）；
        // 近 3 个月 9、10 月每月 4 夜 432/480=90%（间隔 48 分钟），
        // 11 月上半月 2 夜 90%、下半月 2 夜 80%；
        // 本月至今 1 夜 408/480=85%（间隔 72 分钟）。
        for month in [6, 7, 8] {
            for day in [2, 9, 17, 24] {
                samples += splitNight(month: month, day: day, asleep: 384, span: 480)
            }
        }
        for month in [9, 10] {
            for day in [2, 9, 17, 24] {
                samples += splitNight(month: month, day: day, asleep: 432, span: 480)
            }
        }
        samples += splitNight(month: 11, day: 2, asleep: 432, span: 480)
        samples += splitNight(month: 11, day: 9, asleep: 432, span: 480)
        samples += splitNight(month: 11, day: 17, asleep: 384, span: 480)
        samples += splitNight(month: 11, day: 24, asleep: 384, span: 480)
        samples += splitNight(month: 12, day: 10, asleep: 408, span: 480)
        let calendar8 = SleepDeepeningPhase8.evaluate(
            samples, endingAt: now, calendar: calendar).efficiencyCalendar
        XCTAssertEqual(calendar8.months.map(\.nights), [4, 4, 4, 4, 4, 4, 1])
        XCTAssertEqual(calendar8.months.first?.medianEfficiency ?? -1, 0.8, accuracy: 0.001)
        // 11 月：整月中位 85%，上半月 90%、下半月 80%。
        XCTAssertEqual(calendar8.months[5].medianEfficiency ?? -1, 0.85, accuracy: 0.001)
        XCTAssertEqual(calendar8.months[5].firstHalfMedianEfficiency ?? -1, 0.9, accuracy: 0.001)
        XCTAssertEqual(calendar8.months[5].secondHalfMedianEfficiency ?? -1, 0.8, accuracy: 0.001)
        XCTAssertTrue(calendar8.months[5].lineText.contains("效率中位约 85%"))
        XCTAssertTrue(calendar8.months[5].lineText.contains("下半月醒来中位 80%"))
        // 近 3 月合并中位：90%×10、80%×2，中位 90%。
        XCTAssertEqual(calendar8.recentMedian ?? -1, 0.9, accuracy: 0.001)
        XCTAssertEqual(calendar8.priorMedian ?? -1, 0.8, accuracy: 0.001)
        XCTAssertTrue(calendar8.summaryLine.contains("高约 10.0 个百分点"))
        XCTAssertTrue(calendar8.summaryLine.contains("不是卧床效率"))
        XCTAssertTrue(calendar8.summaryLine.contains("本月至今不与整月比"))
    }

    func testMonthBoundariesAndInsufficient() {
        var samples: [SleepInterval] = []
        // 5/31 窗口外、6/1 首个完整月、11/30 最后完整月（下半月）、
        // 12/1 本月至今（上半月）、今天不进、12/19 未来排除。
        samples += night(month: 5, day: 31, minutes: 420)
        samples += night(month: 6, day: 1, minutes: 420)
        samples += night(month: 11, day: 30, minutes: 480)
        samples += night(month: 12, day: 1, minutes: 450)
        samples += night(month: 12, day: 18, minutes: 480)
        samples += night(month: 12, day: 19, minutes: 480)
        let report = SleepDeepeningPhase8.evaluate(samples, endingAt: now,
                                                   calendar: calendar)
        XCTAssertEqual(report.durationCalendar.months.map(\.nights),
                       [1, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(report.durationCalendar.outsideWindowNights, 1)
        XCTAssertEqual(report.durationCalendar.futureExcluded, 1)
        XCTAssertNil(report.durationCalendar.months[1].medianMinutes)
        XCTAssertTrue(report.durationCalendar.months[1].lineText.contains("没有记录到主睡眠"))
        XCTAssertNil(report.durationCalendar.months[5].firstHalfMedianMinutes)
        XCTAssertEqual(report.durationCalendar.months[5].secondHalfMedianMinutes ?? -1,
                       480, accuracy: 0.001)
        XCTAssertNil(report.durationCalendar.recentMedianMinutes)
        XCTAssertNil(report.efficiencyCalendar.recentMedian)
        XCTAssertTrue(report.durationCalendar.summaryLine.contains("各满 12 夜才比较时长"))
        XCTAssertTrue(report.efficiencyCalendar.summaryLine.contains("各满 12 夜才比较睡眠效率"))
    }

    func testEmptyAndTodayOnly() {
        let empty = SleepDeepeningPhase8.evaluate([], endingAt: now,
                                                  calendar: calendar)
        XCTAssertEqual(empty.durationCalendar.months.map(\.nights),
                       [0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(empty.efficiencyCalendar.months.count, 7)
        XCTAssertNil(empty.durationCalendar.months.first?.medianMinutes)
        XCTAssertTrue(empty.durationCalendar.summaryLine.contains("记录不足不硬算"))
        XCTAssertTrue(empty.durationCalendar.summaryLine.contains("没有记录不等于没睡好"))

        // 只有今天醒来一夜：未算完整日，不进月历也不算未来。
        let todayOnly = SleepDeepeningPhase8.evaluate(
            night(month: 12, day: 18, minutes: 480), endingAt: now,
            calendar: calendar)
        XCTAssertEqual(todayOnly.durationCalendar.months.map(\.nights),
                       [0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(todayOnly.durationCalendar.futureExcluded, 0)
        XCTAssertEqual(todayOnly.durationCalendar.outsideWindowNights, 0)
    }
}
