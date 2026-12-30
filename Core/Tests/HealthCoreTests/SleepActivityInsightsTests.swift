import XCTest
@testable import HealthCore

final class SleepActivityInsightsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day,
                                           hour: hour, minute: minute))!
    }

    /// 一夜主睡眠：醒来日 wakeDay 的 wakeHour 醒，前一晚 onsetHour 入睡。
    private func night(wakeDay: Int, onsetHour: Int = 23, onsetMinute: Int = 0,
                       wakeHour: Int = 7, wakeMinute: Int = 0) -> SleepInterval {
        let end = date(12, wakeDay, wakeHour, wakeMinute)
        var start = date(12, wakeDay, onsetHour, onsetMinute)
        if start >= end { start = calendar.date(byAdding: .day, value: -1, to: start)! }
        return SleepInterval(start: start, end: end, stage: .core)
    }

    // MARK: 睡眠规律性

    func testClockTextWraps() {
        XCTAssertEqual(SleepActivityInsights.clockText(0), "00:00")
        XCTAssertEqual(SleepActivityInsights.clockText(23 * 60 + 5), "23:05")
        XCTAssertEqual(SleepActivityInsights.clockText(1440), "00:00")
        XCTAssertEqual(SleepActivityInsights.clockText(-10), "23:50")
    }

    func testOnsetMedianAcrossMidnight() {
        // 7 夜：3 夜 23:50 入睡、4 夜 00:10 入睡，典型入睡应约 00:10 而非中午。
        var samples: [SleepInterval] = []
        for day in 8...10 { samples.append(night(wakeDay: day, onsetHour: 23, onsetMinute: 50)) }
        for day in 11...14 {
            samples.append(night(wakeDay: day, onsetHour: 0, onsetMinute: 10, wakeMinute: 10))
        }
        let result = SleepActivityInsights.sleepRegularity30(samples, endingAt: date(12, 16),
                                                             calendar: calendar)
        XCTAssertEqual(result.nights, 7)
        XCTAssertEqual(result.typicalOnset ?? -1, 10, accuracy: 0.001)
        XCTAssertEqual(result.onsetSpread ?? -1, 20, accuracy: 0.001)
        XCTAssertEqual(result.typicalWake ?? -1, 430, accuracy: 0.001)
        XCTAssertEqual(result.wakeSpread ?? -1, 10, accuracy: 0.001)
        XCTAssertTrue(result.summaryLine.contains("典型入睡 00:10"))
        XCTAssertTrue(result.summaryLine.contains("典型醒来 07:10"))
    }

    func testWeekendWakeDelay() {
        // 2026-12-01 周二起 14 夜；周末醒来日 5/6/12/13 日 08:00 醒，工作日 07:00。
        var samples: [SleepInterval] = []
        for day in 1...14 {
            let weekend = [5, 6, 12, 13].contains(day)
            samples.append(night(wakeDay: day, wakeHour: weekend ? 8 : 7))
        }
        let result = SleepActivityInsights.sleepRegularity30(samples, endingAt: date(12, 16),
                                                             calendar: calendar)
        XCTAssertEqual(result.nights, 14)
        XCTAssertEqual(result.weekdayNights, 10)
        XCTAssertEqual(result.weekendNights, 4)
        XCTAssertEqual(result.weekendWakeDelay ?? -1, 60, accuracy: 0.001)
        XCTAssertTrue(result.summaryLine.contains("周末通常比工作日晚醒约 60 分钟"))
    }

    func testInsufficientNightsAndNapExcluded() {
        var samples = (12...14).map { night(wakeDay: $0) }
        // 只有 60 分钟午睡的一天不算主睡眠夜。
        samples.append(SleepInterval(start: date(12, 15, 13), end: date(12, 15, 14), stage: .core))
        let result = SleepActivityInsights.sleepRegularity30(samples, endingAt: date(12, 16),
                                                             calendar: calendar)
        XCTAssertEqual(result.nights, 3)
        XCTAssertNil(result.typicalOnset)
        XCTAssertNil(result.weekendWakeDelay)
        XCTAssertTrue(result.summaryLine.contains("只有 3 夜"))
    }

    func testTodayWakeNotCountedAsCompleteDay() {
        var samples = (8...14).map { night(wakeDay: $0) }
        samples.append(night(wakeDay: 16)) // 今天醒来，未完整日不进窗口
        let result = SleepActivityInsights.sleepRegularity30(samples, endingAt: date(12, 16),
                                                             calendar: calendar)
        XCTAssertEqual(result.nights, 7)
    }

    // MARK: 活动周趋势

    func testActivityWeeklyTrendAndGoal() {
        // 最近完整周 12-09...12-15 步数中位 8000；再前一周 12-02...12-08 中位 6000。
        var points: [TrendPoint] = []
        for day in 9...15 { points.append(TrendPoint(recordedAt: date(12, day), value: 8000)) }
        for day in 2...8 { points.append(TrendPoint(recordedAt: date(12, day), value: 6000)) }
        points.append(TrendPoint(recordedAt: date(12, 16), value: 20000)) // 今天不进完整日
        points.append(TrendPoint(recordedAt: date(12, 15, 8), value: 3000)) // 同日取最大值
        let result = SleepActivityInsights.activityWeekly(steps: points, endingAt: date(12, 16),
                                                          calendar: calendar)
        XCTAssertEqual(result.recentDays, 7)
        XCTAssertEqual(result.priorDays, 7)
        XCTAssertEqual(result.recentMedianSteps ?? -1, 8000, accuracy: 0.001)
        XCTAssertEqual(result.goalDays, 7)
        XCTAssertEqual(result.changePercent ?? -1, 100.0 / 3, accuracy: 0.001)
        XCTAssertTrue(result.summaryLine.contains("多约 33%"))
    }

    func testActivityMissingDaysNotZero() {
        // 最近周只有 3 天记录：中位只按有记录天算，趋势不硬判。
        let points = [9, 11, 13].map { TrendPoint(recordedAt: date(12, $0), value: 9000) }
            + (2...8).map { TrendPoint(recordedAt: date(12, $0), value: 6000) }
        let result = SleepActivityInsights.activityWeekly(steps: points, endingAt: date(12, 16),
                                                          calendar: calendar)
        XCTAssertEqual(result.recentDays, 3)
        XCTAssertEqual(result.recentMedianSteps ?? -1, 9000, accuracy: 0.001)
        XCTAssertNil(result.changePercent)
        XCTAssertTrue(result.summaryLine.contains("有记录 3 天"))
    }

    func testActivityNoRecords() {
        let result = SleepActivityInsights.activityWeekly(steps: [], endingAt: date(12, 16),
                                                          calendar: calendar)
        XCTAssertNil(result.recentMedianSteps)
        XCTAssertTrue(result.summaryLine.contains("无记录不按 0 步算"))
    }

    // MARK: 体征趋势

    func testVitalsTrendDirection() {
        var points: [TrendPoint] = []
        for day in 9...15 { points.append(TrendPoint(recordedAt: date(12, day), value: 14.0)) }
        for day in 2...8 { points.append(TrendPoint(recordedAt: date(12, day), value: 13.5)) }
        let result = SleepActivityInsights.vitalsTrend(points: points, endingAt: date(12, 16),
                                                       calendar: calendar)
        XCTAssertEqual(result.change ?? -1, 0.5, accuracy: 0.001)
        let line = result.summaryLine(name: "呼吸频率", unit: "次/分", decimals: 1)
        XCTAssertTrue(line.contains("中位 14.0 次/分"))
        XCTAssertTrue(line.contains("高约 0.5 次/分"))
    }

    func testVitalsTrendInsufficientPriorWeek() {
        let points = (9...15).map { TrendPoint(recordedAt: date(12, $0), value: 97) }
        let result = SleepActivityInsights.vitalsTrend(points: points, endingAt: date(12, 16),
                                                       calendar: calendar)
        XCTAssertNil(result.change)
        XCTAssertTrue(result.summaryLine(name: "血氧", unit: "%", decimals: 0)
            .contains("暂不比较"))
    }
}
