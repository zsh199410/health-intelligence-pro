import XCTest
@testable import HealthCore

final class SleepDeepeningPhase6Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午。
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
    /// 须 <2 小时才归一夜，与五期修复口径一致）。
    private func splitNight(year: Int = 2026, month: Int, day: Int,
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

    func testDurationAgeDistribution() {
        var samples: [SleepInterval] = []
        // 近 7 天（醒来距今 1–3 天）：3 夜 × 480 分；
        // 7–29 天前（7、8 天）：2 夜 × 450 分；
        // 30–89 天前（58、59 天）：2 夜 × 420 分；
        // 90 天及以上前（91、92、139 天）：3 夜 × 420 分。
        // 今天醒来不进完整日、未来 1 夜排除。
        for day in [15, 16, 17] { samples += night(month: 12, day: day, minutes: 480) }
        for day in [10, 11] { samples += night(month: 12, day: day, minutes: 450) }
        for day in [20, 21] { samples += night(month: 10, day: day, minutes: 420) }
        samples += night(month: 9, day: 17, minutes: 420)
        samples += night(month: 9, day: 18, minutes: 420)
        samples += night(month: 8, day: 1, minutes: 420)
        samples += night(month: 12, day: 18, minutes: 480)
        samples += night(month: 12, day: 25, minutes: 480)
        let report = SleepDeepeningPhase6.evaluate(samples, endingAt: now,
                                                   calendar: calendar)
        let age = report.durationAge
        XCTAssertEqual(age.bands.map(\.nights), [3, 2, 2, 3])
        XCTAssertEqual(age.totalNights, 10)
        XCTAssertEqual(age.latestAgeDays, 1)
        XCTAssertEqual(age.futureExcluded, 1)
        XCTAssertEqual(age.bands.first?.sharePercent ?? -1, 30, accuracy: 0.001)
        XCTAssertEqual(age.bands.first?.medianMinutes ?? -1, 480, accuracy: 0.001)
        XCTAssertEqual(age.bands.last?.medianMinutes ?? -1, 420, accuracy: 0.001)
        XCTAssertTrue(age.bands.first?.lineText.contains("占 30%") ?? false)
        XCTAssertTrue(age.bands.first?.lineText.contains("8 小时 0 分钟") ?? false)
        XCTAssertTrue(age.summaryLine.contains("最近一夜是 1 天前醒来的"))
        XCTAssertTrue(age.summaryLine.contains("近 7 天时长中位比 90 天及以上前长约 60 分钟"))
        XCTAssertTrue(age.summaryLine.contains("年龄只说明记录新不新"))
        XCTAssertTrue(age.summaryLine.contains("1 夜记录时间在未来"))
    }

    func testSeasonalEfficiencyTrend() {
        var samples: [SleepInterval] = []
        // 去年冬（2025-12）：7 夜 384/480=80%；秋（2026-10）：7 夜
        // 408/480=85%；本季冬（2026-12-01…07）：7 夜 432/480=90%；
        // 未来 1 夜排除。清醒间隔 96/72/48 分钟，均 <2 小时归一夜。
        for day in 1...7 {
            samples += splitNight(year: 2025, month: 12, day: day, asleep: 384, span: 480)
            samples += splitNight(month: 10, day: day, asleep: 408, span: 480)
            samples += splitNight(month: 12, day: day, asleep: 432, span: 480)
        }
        samples += night(month: 12, day: 25, minutes: 480)
        let report = SleepDeepeningPhase6.evaluate(samples, endingAt: now,
                                                   calendar: calendar)
        let trend = report.seasonalEfficiency
        XCTAssertEqual(trend.seasons.map(\.nights), [7, 0, 0, 7, 7])
        XCTAssertEqual(trend.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(trend.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(trend.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(trend.seasons.first?.medianEfficiency ?? -1, 0.8, accuracy: 0.001)
        XCTAssertEqual(trend.seasons[3].medianEfficiency ?? -1, 0.85, accuracy: 0.001)
        XCTAssertEqual(trend.seasons.last?.medianEfficiency ?? -1, 0.9, accuracy: 0.001)
        XCTAssertNil(trend.seasons[1].medianEfficiency)
        XCTAssertTrue(trend.seasons[1].lineText.contains("没有记录到主睡眠"))
        XCTAssertTrue(trend.seasons.last?.lineText.contains("效率中位约 90%") ?? false)
        XCTAssertTrue(trend.summaryLine.contains("本季效率中位比上一季高约 5.0 个百分点"))
        XCTAssertTrue(trend.summaryLine.contains("本季效率中位比去年同季高约 10.0 个百分点"))
        XCTAssertTrue(trend.summaryLine.contains("不是卧床效率"))
        XCTAssertTrue(trend.summaryLine.contains("1 夜记录时间在未来"))
    }

    func testAgeBoundariesAndInsufficient() {
        var samples: [SleepInterval] = []
        // 年龄边界 6 / 7 / 29 / 30 / 89 / 90 天各 1 夜 × 420 分。
        samples += night(month: 12, day: 12, minutes: 420) // 6 天
        samples += night(month: 12, day: 11, minutes: 420) // 7 天
        samples += night(month: 11, day: 19, minutes: 420) // 29 天
        samples += night(month: 11, day: 18, minutes: 420) // 30 天
        samples += night(month: 9, day: 20, minutes: 420) // 89 天
        samples += night(month: 9, day: 19, minutes: 420) // 90 天
        let report = SleepDeepeningPhase6.evaluate(samples, endingAt: now,
                                                   calendar: calendar)
        XCTAssertEqual(report.durationAge.bands.map(\.nights), [1, 2, 2, 1])
        XCTAssertEqual(report.durationAge.latestAgeDays, 6)
        XCTAssertTrue(report.durationAge.summaryLine.contains("各满 3 夜才比较时长"))
        // 本季只有 2 夜，效率季节对照不足不硬算。
        XCTAssertEqual(report.seasonalEfficiency.seasons.map(\.nights), [0, 0, 0, 4, 2])
        XCTAssertTrue(report.seasonalEfficiency.summaryLine.contains("各满 7 夜才比较效率"))
    }

    func testEmptyAndTodayOnly() {
        let empty = SleepDeepeningPhase6.evaluate([], endingAt: now,
                                                  calendar: calendar)
        XCTAssertEqual(empty.durationAge.bands.map(\.nights), [0, 0, 0, 0])
        XCTAssertEqual(empty.durationAge.totalNights, 0)
        XCTAssertNil(empty.durationAge.latestAgeDays)
        XCTAssertNil(empty.durationAge.bands.first?.medianMinutes)
        XCTAssertTrue(empty.durationAge.summaryLine.contains("没有记录到完整日主睡眠"))
        XCTAssertTrue(empty.durationAge.summaryLine.contains("没有记录不等于没睡好"))
        XCTAssertEqual(empty.seasonalEfficiency.seasons.map(\.nights), [0, 0, 0, 0, 0])
        XCTAssertTrue(empty.seasonalEfficiency.summaryLine.contains("各满 7 夜才比较效率"))

        // 只有今天醒来一夜：未算完整日，不进分布也不算未来。
        let todayOnly = SleepDeepeningPhase6.evaluate(
            night(month: 12, day: 18, minutes: 480), endingAt: now,
            calendar: calendar)
        XCTAssertEqual(todayOnly.durationAge.totalNights, 0)
        XCTAssertEqual(todayOnly.durationAge.futureExcluded, 0)
    }
}
