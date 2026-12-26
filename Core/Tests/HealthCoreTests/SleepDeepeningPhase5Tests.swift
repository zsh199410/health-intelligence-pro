import XCTest
@testable import HealthCore

final class SleepDeepeningPhase5Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午；本周自 12-14 周一起，
    /// 8 个完整周为 10-19 那周 … 12-07 那周。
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
    /// 两段主睡眠：睡着 asleep 分钟、首末跨度 span 分钟（中间清醒间隔）。
    private func splitNight(month: Int, day: Int, asleep: Int,
                            span: Int) -> [SleepInterval] {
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

    func testSeasonalDurationTrend() {
        var samples: [SleepInterval] = []
        // 去年冬（2025-12）：7 夜 × 450 分；秋（2026-10）：7 夜 × 420 分；
        // 本季冬（2026-12-01…07）：7 夜 × 480 分；未来 1 夜排除。
        for day in 1...7 {
            samples += night(year: 2025, month: 12, day: day, minutes: 450)
            samples += night(month: 10, day: day, minutes: 420)
            samples += night(month: 12, day: day, minutes: 480)
        }
        samples += night(month: 12, day: 25, minutes: 480)
        let report = SleepDeepeningPhase5.evaluate(samples, endingAt: now,
                                                   calendar: calendar)
        let trend = report.seasonalDuration
        XCTAssertEqual(trend.seasons.map(\.nights), [7, 0, 0, 7, 7])
        XCTAssertEqual(trend.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(trend.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(trend.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(trend.seasons.last?.medianMinutes ?? -1, 480, accuracy: 0.001)
        XCTAssertNil(trend.seasons[1].medianMinutes)
        XCTAssertTrue(trend.seasons[1].lineText.contains("没有记录到主睡眠"))
        XCTAssertTrue(trend.seasons.last?.lineText.contains("8 小时 0 分钟") ?? false)
        // 本季 480 vs 上一季 420 长 60 分；vs 去年同季 450 长 30 分。
        XCTAssertTrue(trend.summaryLine.contains("本季时长中位比上一季长约 60 分钟"))
        XCTAssertTrue(trend.summaryLine.contains("本季时长中位比去年同季长约 30 分钟"))
        XCTAssertTrue(trend.summaryLine.contains("本季还没过完"))
        XCTAssertEqual(trend.futureExcluded, 1)
        XCTAssertTrue(trend.summaryLine.contains("1 夜记录时间在未来"))
    }

    func testSeasonalDurationInsufficientAndEmpty() {
        // 本季只有 3 夜，两边都不能比。
        var samples: [SleepInterval] = []
        for day in 1...3 {
            samples += night(month: 12, day: day, minutes: 480)
        }
        let trend = SleepDeepeningPhase5.evaluate(samples, endingAt: now,
                                                  calendar: calendar)
            .seasonalDuration
        XCTAssertEqual(trend.seasons.map(\.nights), [0, 0, 0, 0, 3])
        XCTAssertTrue(trend.summaryLine.contains("各满 7 夜才比较时长"))
        XCTAssertTrue(trend.summaryLine.contains("本季 3 夜"))

        let empty = SleepDeepeningPhase5.evaluate([], endingAt: now,
                                                  calendar: calendar)
        XCTAssertEqual(empty.seasonalDuration.seasons.map(\.nights),
                       [0, 0, 0, 0, 0])
        XCTAssertTrue(empty.seasonalDuration.summaryLine.contains("各满 7 夜"))
        XCTAssertEqual(empty.efficiencyCalendar.weeks.count, 9)
        XCTAssertTrue(empty.efficiencyCalendar.summaryLine.contains("各满 8 夜"))
    }

    func testEfficiencyWeeklyCalendar() {
        // 8 个完整周每周 2 夜：此前 4 周效率 384/480=80%（清醒间隔 96 分钟 <2 小时归一夜），
        // 近 4 周 420/480=87.5%；本周至今 1 夜单列不进比较。
        var samples: [SleepInterval] = []
        let weekStarts: [(Int, Int)] = [(10, 19), (10, 26), (11, 2), (11, 9),
                                        (11, 16), (11, 23), (11, 30), (12, 7)]
        for (index, start) in weekStarts.enumerated() {
            let asleep = index < 4 ? 384 : 420
            samples += splitNight(month: start.0, day: start.1 + 1,
                                  asleep: asleep, span: 480)
            samples += splitNight(month: start.0, day: start.1 + 3,
                                  asleep: asleep, span: 480)
        }
        samples += splitNight(month: 12, day: 15, asleep: 420, span: 480)
        let calendarReport = SleepDeepeningPhase5.evaluate(
            samples, endingAt: now, calendar: calendar).efficiencyCalendar
        XCTAssertEqual(calendarReport.weeks.count, 9)
        XCTAssertEqual(calendarReport.weeks.map(\.nights),
                       [2, 2, 2, 2, 2, 2, 2, 2, 1])
        XCTAssertEqual(calendarReport.weeks.first?.label, "10月19日那周")
        XCTAssertEqual(calendarReport.weeks.last?.label, "本周至今")
        XCTAssertEqual(calendarReport.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(calendarReport.priorMedian ?? -1, 0.8, accuracy: 0.001)
        XCTAssertEqual(calendarReport.recentMedian ?? -1, 0.875, accuracy: 0.001)
        XCTAssertTrue(calendarReport.summaryLine.contains(
            "近 4 个完整周效率中位 88%"))
        XCTAssertTrue(calendarReport.summaryLine.contains(
            "此前 4 个完整周 80%"))
        XCTAssertTrue(calendarReport.summaryLine.contains("高约 7.5 个百分点"))
        XCTAssertTrue(calendarReport.summaryLine.contains("不是卧床效率"))
    }

    func testEfficiencyInsufficientAndTodayExcluded() {
        // 只有近 4 周有记录（8 夜）、此前无记录：不比较；
        // 今天（12-18）醒来的夜不进完整日口径。
        var samples: [SleepInterval] = []
        for start in [(11, 16), (11, 23), (11, 30), (12, 7)] {
            samples += splitNight(month: start.0, day: start.1 + 1,
                                  asleep: 420, span: 480)
            samples += splitNight(month: start.0, day: start.1 + 3,
                                  asleep: 420, span: 480)
        }
        samples += night(month: 12, day: 18, minutes: 480)
        let report = SleepDeepeningPhase5.evaluate(samples, endingAt: now,
                                                   calendar: calendar)
        XCTAssertNil(report.efficiencyCalendar.recentMedian)
        XCTAssertNil(report.efficiencyCalendar.priorMedian)
        XCTAssertTrue(report.efficiencyCalendar.summaryLine.contains("各满 8 夜"))
        XCTAssertEqual(report.efficiencyCalendar.weeks.last?.nights, 0)
        // 本季冬只数 11-16…12-10 中落在 12 月的夜：12-01、12-03、
        // 12-08、12-10 共 4 夜，今天醒来的不计。
        XCTAssertEqual(report.seasonalDuration.seasons.last?.nights, 4)
    }
}
