import XCTest
@testable import HealthCore

final class SleepDeepeningPhase10Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午；上一完整自然年为 2025 年，
    /// 本年至今为 2026 年（星期已用 date 核）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }
    /// 主睡眠一夜：醒来日 6:00 醒，睡着 minutes 分钟（单段，效率 100%）。
    private func night(year: Int, month: Int, day: Int,
                       minutes: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 6))!
        return [SleepInterval(
            start: end.addingTimeInterval(TimeInterval(-minutes * 60)),
            end: end, stage: .core)]
    }
    /// 两段主睡眠：睡着 asleep 分钟、首末跨度 span 分钟（中间清醒间隔
    /// 须 <2 小时才归一夜，与五至九期口径一致）。
    private func splitNight(year: Int, month: Int, day: Int,
                            asleep: Int, span: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 6))!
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

    func testDurationAnnualCalendar() {
        var samples: [SleepInterval] = []
        // 2025 年每月 2、16 日醒来各一夜：1–6 月 420 分、7–12 月
        // 480 分，共 24 夜，整年中位 (420+480)/2=450，年内四季
        // 420/420/480/480。
        // 2026 年 1–9 月每月 2、16 日各 480 分（18 夜），10/2 与
        // 12/16 各 540 分，共 20 夜，整年中位 480，年内四季
        // 480/480/480/540。2024/12/31 窗口外 1 夜、今天醒来不进
        // 完整日、未来 1 夜排除。
        for month in 1...12 {
            for day in [2, 16] {
                samples += night(year: 2025, month: month, day: day,
                                 minutes: month <= 6 ? 420 : 480)
            }
        }
        for month in 1...9 {
            for day in [2, 16] {
                samples += night(year: 2026, month: month, day: day,
                                 minutes: 480)
            }
        }
        samples += night(year: 2026, month: 10, day: 2, minutes: 540)
        samples += night(year: 2026, month: 12, day: 16, minutes: 540)
        samples += night(year: 2024, month: 12, day: 31, minutes: 420)
        samples += night(year: 2026, month: 12, day: 18, minutes: 480)
        samples += night(year: 2026, month: 12, day: 25, minutes: 480)
        let calendar10 = SleepDeepeningPhase10.evaluate(
            samples, endingAt: now, calendar: calendar).durationCalendar
        XCTAssertEqual(calendar10.years.map(\.nights), [24, 20])
        XCTAssertEqual(calendar10.years.first?.label, "2025年")
        XCTAssertEqual(calendar10.years.last?.label, "本年至今（2026年）")
        XCTAssertEqual(calendar10.years.last?.isCurrentYear, true)
        XCTAssertEqual(calendar10.years.first?.medianMinutes ?? -1, 450, accuracy: 0.001)
        XCTAssertEqual(calendar10.years[0].quarterMedianMinutes[0] ?? -1, 420, accuracy: 0.001)
        XCTAssertEqual(calendar10.years[0].quarterMedianMinutes[3] ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar10.years[1].medianMinutes ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(calendar10.years[1].quarterMedianMinutes[3] ?? -1, 540, accuracy: 0.001)
        XCTAssertTrue(calendar10.years[1].lineText.contains("第4季度醒来中位 9 小时 0 分钟"))
        XCTAssertEqual(calendar10.outsideWindowNights, 1)
        XCTAssertEqual(calendar10.futureExcluded, 1)
        XCTAssertTrue(calendar10.summaryLine.contains("本年至今只含截至昨日的醒来日"))
        XCTAssertTrue(calendar10.summaryLine.contains("单独列出不与整年比"))
        XCTAssertTrue(calendar10.summaryLine.contains("没有记录不等于没睡好"))
        XCTAssertTrue(calendar10.summaryLine.contains("1 夜在年度窗口外"))
        XCTAssertTrue(calendar10.summaryLine.contains("1 夜记录时间在未来"))
    }

    func testEfficiencyAnnualSplitCalendar() {
        var samples: [SleepInterval] = []
        // 2025 年每月 2、16 日各一夜：1–6 月 384/480=80%（清醒
        // 间隔 96 分钟）、7–12 月 432/480=90%（间隔 48 分钟），
        // 共 24 夜，整年中位 85%，年内四季 80/80/90/90。
        // 2026 年 1–9 月每月 2、16 日各 90%（18 夜），12/10 一夜
        // 408/480=85%（间隔 72 分钟），共 19 夜，整年中位 90%，
        // 年内四季 90/90/90/85。
        for month in 1...12 {
            for day in [2, 16] {
                samples += splitNight(year: 2025, month: month, day: day,
                                      asleep: month <= 6 ? 384 : 432, span: 480)
            }
        }
        for month in 1...9 {
            for day in [2, 16] {
                samples += splitNight(year: 2026, month: month, day: day,
                                      asleep: 432, span: 480)
            }
        }
        samples += splitNight(year: 2026, month: 12, day: 10,
                              asleep: 408, span: 480)
        let calendar10 = SleepDeepeningPhase10.evaluate(
            samples, endingAt: now, calendar: calendar).efficiencyCalendar
        XCTAssertEqual(calendar10.years.map(\.nights), [24, 19])
        XCTAssertEqual(calendar10.years.first?.medianEfficiency ?? -1, 0.85, accuracy: 0.001)
        XCTAssertEqual(calendar10.years[0].quarterMedianEfficiencies[0] ?? -1, 0.8, accuracy: 0.001)
        XCTAssertEqual(calendar10.years[0].quarterMedianEfficiencies[3] ?? -1, 0.9, accuracy: 0.001)
        XCTAssertEqual(calendar10.years[1].medianEfficiency ?? -1, 0.9, accuracy: 0.001)
        XCTAssertEqual(calendar10.years[1].quarterMedianEfficiencies[3] ?? -1, 0.85, accuracy: 0.001)
        XCTAssertTrue(calendar10.years[1].lineText.contains("效率中位约 90%"))
        XCTAssertTrue(calendar10.years[1].lineText.contains("第4季度醒来中位 85%"))
        XCTAssertTrue(calendar10.summaryLine.contains("不是卧床效率"))
        XCTAssertTrue(calendar10.summaryLine.contains("本年至今不与整年比"))
        XCTAssertTrue(calendar10.summaryLine.contains("没有记录不等于当时没睡好"))
    }

    func testYearBoundaries() {
        var samples: [SleepInterval] = []
        // 2024/12/31 窗口外、2025/1/1 上一完整年首日（第 1 季度）、
        // 2025/12/31 上一完整年末日（第 4 季度）、2026/1/1 本年
        // 首日、今天不进、12/19 未来排除。
        samples += night(year: 2024, month: 12, day: 31, minutes: 420)
        samples += night(year: 2025, month: 1, day: 1, minutes: 420)
        samples += night(year: 2025, month: 12, day: 31, minutes: 480)
        samples += night(year: 2026, month: 1, day: 1, minutes: 450)
        samples += night(year: 2026, month: 12, day: 18, minutes: 480)
        samples += night(year: 2026, month: 12, day: 19, minutes: 480)
        let report = SleepDeepeningPhase10.evaluate(samples, endingAt: now,
                                                    calendar: calendar)
        XCTAssertEqual(report.durationCalendar.years.map(\.nights), [2, 1])
        XCTAssertEqual(report.durationCalendar.outsideWindowNights, 1)
        XCTAssertEqual(report.durationCalendar.futureExcluded, 1)
        XCTAssertEqual(report.durationCalendar.years[0].quarterMedianMinutes[0] ?? -1,
                       420, accuracy: 0.001)
        XCTAssertNil(report.durationCalendar.years[0].quarterMedianMinutes[1])
        XCTAssertEqual(report.durationCalendar.years[0].quarterMedianMinutes[3] ?? -1,
                       480, accuracy: 0.001)
        XCTAssertNil(report.durationCalendar.years[1].quarterMedianMinutes[3])
        XCTAssertEqual(report.efficiencyCalendar.years.map(\.nights), [2, 1])
    }

    func testEmptyAndTodayOnly() {
        let empty = SleepDeepeningPhase10.evaluate([], endingAt: now,
                                                   calendar: calendar)
        XCTAssertEqual(empty.durationCalendar.years.map(\.nights), [0, 0])
        XCTAssertEqual(empty.efficiencyCalendar.years.count, 2)
        XCTAssertNil(empty.durationCalendar.years.first?.medianMinutes)
        XCTAssertTrue(empty.durationCalendar.years[0].lineText.contains("没有记录到主睡眠"))
        XCTAssertTrue(empty.durationCalendar.summaryLine.contains("没有记录不等于没睡好"))

        // 只有今天醒来一夜：未算完整日，不进年度也不算未来。
        let todayOnly = SleepDeepeningPhase10.evaluate(
            night(year: 2026, month: 12, day: 18, minutes: 480),
            endingAt: now, calendar: calendar)
        XCTAssertEqual(todayOnly.durationCalendar.years.map(\.nights), [0, 0])
        XCTAssertEqual(todayOnly.durationCalendar.futureExcluded, 0)
        XCTAssertEqual(todayOnly.durationCalendar.outsideWindowNights, 0)
    }
}
