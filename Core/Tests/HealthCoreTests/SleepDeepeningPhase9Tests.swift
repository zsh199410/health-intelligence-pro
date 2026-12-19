import XCTest
@testable import HealthCore

final class SleepDeepeningPhase9Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午；3 个完整季度为 2026 年第 1–3 季度，
    /// 本季度至今为第 4 季度（星期已用 date 核）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }
    /// 主睡眠一夜：醒来日 6:00 醒，睡着 minutes 分钟（单段，效率 100%）。
    private func night(year: Int = 2026, month: Int, day: Int,
                       minutes: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 6))!
        return [SleepInterval(
            start: end.addingTimeInterval(TimeInterval(-minutes * 60)),
            end: end, stage: .core)]
    }
    /// 两段主睡眠：睡着 asleep 分钟、首末跨度 span 分钟（中间清醒间隔
    /// 须 <2 小时才归一夜，与五至八期口径一致）。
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

    func testDurationQuarterlyCalendar() {
        var samples: [SleepInterval] = []
        // 第 1、2 季度每月 2、9、17、24 日醒来各 420 分，每季 12 夜；
        // 第 3 季度 7、8 月各 480 分、9 月各 540 分，共 12 夜。
        // 本季度至今 10/2、12/16 各 450 分；2025/12/31 窗口外 1 夜、
        // 今天醒来不进完整日、未来 1 夜排除。
        for month in [1, 2, 3, 4, 5, 6] {
            for day in [2, 9, 17, 24] {
                samples += night(month: month, day: day, minutes: 420)
            }
        }
        for month in [7, 8] {
            for day in [2, 9, 17, 24] {
                samples += night(month: month, day: day, minutes: 480)
            }
        }
        for day in [2, 9, 17, 24] {
            samples += night(month: 9, day: day, minutes: 540)
        }
        samples += night(month: 10, day: 2, minutes: 450)
        samples += night(month: 12, day: 16, minutes: 450)
        samples += night(year: 2025, month: 12, day: 31, minutes: 420)
        samples += night(month: 12, day: 18, minutes: 480)
        samples += night(month: 12, day: 25, minutes: 480)
        let calendar9 = SleepDeepeningPhase9.evaluate(
            samples, endingAt: now, calendar: calendar).durationCalendar
        XCTAssertEqual(calendar9.quarters.map(\.nights), [12, 12, 12, 2])
        XCTAssertEqual(calendar9.quarters.first?.label, "2026年第1季度")
        XCTAssertEqual(calendar9.quarters.last?.label, "本季度至今（2026年第4季度）")
        XCTAssertEqual(calendar9.quarters.last?.isCurrentQuarter, true)
        XCTAssertEqual(calendar9.quarters.first?.medianMinutes ?? -1, 420, accuracy: 0.001)
        // 第 3 季度：整季中位 480（480×8、540×4），季内三月 480/480/540。
        XCTAssertEqual(calendar9.quarters[2].medianMinutes ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar9.quarters[2].monthMedianMinutes[0] ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar9.quarters[2].monthMedianMinutes[1] ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar9.quarters[2].monthMedianMinutes[2] ?? -1, 540, accuracy: 0.001)
        XCTAssertTrue(calendar9.quarters[2].lineText.contains("首月醒来中位 8 小时 0 分钟"))
        XCTAssertTrue(calendar9.quarters[2].lineText.contains("末月醒来中位 9 小时 0 分钟"))
        // 本季度次月无记录为 nil，不填零。
        XCTAssertNil(calendar9.quarters[3].monthMedianMinutes[1])
        XCTAssertEqual(calendar9.recentMedianMinutes ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar9.priorMedianMinutes ?? -1, 420, accuracy: 0.001)
        XCTAssertEqual(calendar9.outsideWindowNights, 1)
        XCTAssertEqual(calendar9.futureExcluded, 1)
        XCTAssertTrue(calendar9.summaryLine.contains("长约 60 分钟"))
        XCTAssertTrue(calendar9.summaryLine.contains("本季度至今只含截至昨日的醒来日"))
        XCTAssertTrue(calendar9.summaryLine.contains("1 夜在季度窗口外"))
        XCTAssertTrue(calendar9.summaryLine.contains("1 夜记录时间在未来"))
    }

    func testEfficiencyQuarterlySplitCalendar() {
        var samples: [SleepInterval] = []
        // 第 1、2 季度每月 4 夜 384/480=80%（清醒间隔 96 分钟）；
        // 第 3 季度 7、8 月每月 4 夜 432/480=90%（间隔 48 分钟），
        // 9 月 4 夜 80%；本季度至今 1 夜 408/480=85%（间隔 72 分钟）。
        for month in [1, 2, 3, 4, 5, 6] {
            for day in [2, 9, 17, 24] {
                samples += splitNight(month: month, day: day, asleep: 384, span: 480)
            }
        }
        for month in [7, 8] {
            for day in [2, 9, 17, 24] {
                samples += splitNight(month: month, day: day, asleep: 432, span: 480)
            }
        }
        for day in [2, 9, 17, 24] {
            samples += splitNight(month: 9, day: day, asleep: 384, span: 480)
        }
        samples += splitNight(month: 12, day: 10, asleep: 408, span: 480)
        let calendar9 = SleepDeepeningPhase9.evaluate(
            samples, endingAt: now, calendar: calendar).efficiencyCalendar
        XCTAssertEqual(calendar9.quarters.map(\.nights), [12, 12, 12, 1])
        XCTAssertEqual(calendar9.quarters.first?.medianEfficiency ?? -1, 0.8, accuracy: 0.001)
        // 第 3 季度：整季中位 90%（90%×8、80%×4），季内三月 90/90/80。
        XCTAssertEqual(calendar9.quarters[2].medianEfficiency ?? -1, 0.9, accuracy: 0.001)
        XCTAssertEqual(calendar9.quarters[2].monthMedianEfficiencies[0] ?? -1, 0.9, accuracy: 0.001)
        XCTAssertEqual(calendar9.quarters[2].monthMedianEfficiencies[2] ?? -1, 0.8, accuracy: 0.001)
        XCTAssertTrue(calendar9.quarters[2].lineText.contains("效率中位约 90%"))
        XCTAssertTrue(calendar9.quarters[2].lineText.contains("末月醒来中位 80%"))
        XCTAssertEqual(calendar9.recentMedian ?? -1, 0.9, accuracy: 0.001)
        XCTAssertEqual(calendar9.priorMedian ?? -1, 0.8, accuracy: 0.001)
        XCTAssertTrue(calendar9.summaryLine.contains("高约 10.0 个百分点"))
        XCTAssertTrue(calendar9.summaryLine.contains("不是卧床效率"))
        XCTAssertTrue(calendar9.summaryLine.contains("本季度至今不与整季比"))
    }

    func testQuarterBoundariesAndInsufficient() {
        var samples: [SleepInterval] = []
        // 2025/12/31 窗口外、2026/1/1 首个完整季度、9/30 最后完整
        // 季度末月、10/1 本季度至今首月、今天不进、12/19 未来排除。
        samples += night(year: 2025, month: 12, day: 31, minutes: 420)
        samples += night(month: 1, day: 1, minutes: 420)
        samples += night(month: 9, day: 30, minutes: 480)
        samples += night(month: 10, day: 1, minutes: 450)
        samples += night(month: 12, day: 18, minutes: 480)
        samples += night(month: 12, day: 19, minutes: 480)
        let report = SleepDeepeningPhase9.evaluate(samples, endingAt: now,
                                                   calendar: calendar)
        XCTAssertEqual(report.durationCalendar.quarters.map(\.nights),
                       [1, 0, 1, 1])
        XCTAssertEqual(report.durationCalendar.outsideWindowNights, 1)
        XCTAssertEqual(report.durationCalendar.futureExcluded, 1)
        XCTAssertNil(report.durationCalendar.quarters[1].medianMinutes)
        XCTAssertTrue(report.durationCalendar.quarters[1].lineText.contains("没有记录到主睡眠"))
        XCTAssertNil(report.durationCalendar.quarters[2].monthMedianMinutes[0])
        XCTAssertEqual(report.durationCalendar.quarters[2].monthMedianMinutes[2] ?? -1,
                       480, accuracy: 0.001)
        XCTAssertNil(report.durationCalendar.recentMedianMinutes)
        XCTAssertNil(report.efficiencyCalendar.recentMedian)
        XCTAssertTrue(report.durationCalendar.summaryLine.contains("各满 12 夜才比较时长"))
        XCTAssertTrue(report.efficiencyCalendar.summaryLine.contains("各满 12 夜才比较睡眠效率"))
    }

    func testEmptyAndTodayOnly() {
        let empty = SleepDeepeningPhase9.evaluate([], endingAt: now,
                                                  calendar: calendar)
        XCTAssertEqual(empty.durationCalendar.quarters.map(\.nights),
                       [0, 0, 0, 0])
        XCTAssertEqual(empty.efficiencyCalendar.quarters.count, 4)
        XCTAssertNil(empty.durationCalendar.quarters.first?.medianMinutes)
        XCTAssertTrue(empty.durationCalendar.summaryLine.contains("记录不足不硬算"))
        XCTAssertTrue(empty.durationCalendar.summaryLine.contains("没有记录不等于没睡好"))

        // 只有今天醒来一夜：未算完整日，不进季度也不算未来。
        let todayOnly = SleepDeepeningPhase9.evaluate(
            night(month: 12, day: 18, minutes: 480), endingAt: now,
            calendar: calendar)
        XCTAssertEqual(todayOnly.durationCalendar.quarters.map(\.nights),
                       [0, 0, 0, 0])
        XCTAssertEqual(todayOnly.durationCalendar.futureExcluded, 0)
        XCTAssertEqual(todayOnly.durationCalendar.outsideWindowNights, 0)
    }
}
