import XCTest
@testable import HealthCore

final class ReportDeepeningPhase2Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
    }

    /// n 天前中午；n=1...90 落近90完整日，n=91...180 落前90完整日。
    private func daysAgo(_ n: Int) -> Date {
        calendar.date(byAdding: .day, value: -n, to: now)!
    }

    private func quarterlySeries(recent: Double, previous: Double,
                                 recentDays: Int = 30, previousDays: Int = 30)
        -> [WeeklyHealthSummary.DayValue] {
        (1...recentDays).map { .init(date: daysAgo($0), value: recent) }
            + (91..<(91 + previousDays)).map { .init(date: daysAgo($0), value: previous) }
    }

    /// 某年 1 月 1 日起连续 days 天（中午），年度窗内。
    private func yearSeries(year: Int, value: Double, days: Int)
        -> [WeeklyHealthSummary.DayValue] {
        let start = calendar.date(from: DateComponents(
            year: year, month: 1, day: 1, hour: 12))!
        return (0..<days).map {
            .init(date: calendar.date(byAdding: .day, value: $0, to: start)!,
                  value: value)
        }
    }

    // MARK: 季度趋势

    func testQuarterlyComparisonSleepRising() {
        let comparisons = ReportDeepeningPhase2.quarterlyComparisons(
            .init(sleepHours: quarterlySeries(recent: 7.5, previous: 7.0)),
            now: now, calendar: calendar)
        let sleep = comparisons[0]
        XCTAssertTrue(sleep.sufficient)
        XCTAssertEqual(sleep.recentDays, 30)
        XCTAssertEqual(sleep.previousDays, 30)
        XCTAssertEqual(sleep.percentChange ?? 0, 7.142857, accuracy: 0.001)
        XCTAssertTrue(sleep.detailLine.contains("近90天约 7.5 小时（30 天）"))
        XCTAssertTrue(sleep.detailLine.contains("+7.1%"))
        XCTAssertTrue(sleep.detailLine.contains("较前90天上升"))
        XCTAssertTrue(sleep.detailLine.contains("不判断好坏"))
    }

    func testQuarterlyComparisonInsufficientDays() {
        let comparisons = ReportDeepeningPhase2.quarterlyComparisons(
            .init(restingHeartRate: quarterlySeries(recent: 60, previous: 62,
                                                    recentDays: 20, previousDays: 30)),
            now: now, calendar: calendar)
        let resting = comparisons[2]
        XCTAssertFalse(resting.sufficient)
        XCTAssertNil(resting.percentChange)
        XCTAssertTrue(resting.detailLine.contains("近90天有记录 20 天"))
        XCTAssertTrue(resting.detailLine.contains("每段至少 21 天才对比"))
        XCTAssertTrue(resting.detailLine.contains("先不下结论"))
    }

    func testQuarterlyComparisonExcludesTodayFutureAndOutsideWindow() {
        var sleep = quarterlySeries(recent: 7.5, previous: 7.0)
        sleep.append(.init(date: now, value: 20))
        sleep.append(.init(date: daysAgo(-1), value: 20))
        sleep.append(.init(date: daysAgo(181), value: 20))
        let comparisons = ReportDeepeningPhase2.quarterlyComparisons(
            .init(sleepHours: sleep), now: now, calendar: calendar)
        XCTAssertEqual(comparisons[0].recentDays, 30)
        XCTAssertEqual(comparisons[0].previousDays, 30)
        XCTAssertEqual(comparisons[0].recentValue ?? 0, 7.5, accuracy: 0.0001)
    }

    func testQuarterlyPulsePreviousZeroNoPercent() {
        let sessions = (1...4).map {
            WeeklyHealthSummary.PulseSession(date: daysAgo($0 * 10))
        }
        let comparisons = ReportDeepeningPhase2.quarterlyComparisons(
            .init(pulseSessions: sessions), now: now, calendar: calendar)
        let pulse = comparisons[4]
        XCTAssertTrue(pulse.sufficient)
        XCTAssertNil(pulse.percentChange)
        XCTAssertTrue(pulse.detailLine.contains("近90天把脉 4 次"))
        XCTAssertTrue(pulse.detailLine.contains("不算增幅"))
    }

    // MARK: 年度回顾骨架

    func testAnnualReviewSufficientSleep() {
        let review = ReportDeepeningPhase2.annualReview(
            .init(sleepHours: yearSeries(year: 2026, value: 7.5, days: 40)
                  + yearSeries(year: 2025, value: 7.0, days: 40)),
            now: now, calendar: calendar)
        XCTAssertEqual(review.year, 2026)
        let sleep = review.sections[0]
        XCTAssertEqual(sleep.status, .ready)
        XCTAssertEqual(sleep.currentDays, 40)
        XCTAssertEqual(sleep.previousDays, 40)
        XCTAssertEqual(sleep.percentChange ?? 0, 7.142857, accuracy: 0.001)
        XCTAssertTrue(sleep.line.contains("主睡眠：已齐"))
        XCTAssertTrue(sleep.detailLine.contains("本年至今约 7.5 小时（40 天）"))
        XCTAssertTrue(sleep.detailLine.contains("较去年同期上升"))
        XCTAssertTrue(review.summaryLine.contains("2026 年年度回顾骨架 5 个部分：1 已齐"))
        XCTAssertTrue(review.note.contains("缺失不等于正常"))
    }

    func testAnnualReviewPartialAndMissing() {
        let review = ReportDeepeningPhase2.annualReview(
            .init(steps: yearSeries(year: 2026, value: 9000, days: 10)),
            now: now, calendar: calendar)
        let steps = review.sections[1]
        XCTAssertEqual(steps.status, .partial)
        XCTAssertEqual(steps.currentDays, 10)
        XCTAssertEqual(steps.previousDays, 0)
        XCTAssertNil(steps.percentChange)
        XCTAssertTrue(steps.detailLine.contains("每段至少 30 天才对比"))
        let resting = review.sections[2]
        XCTAssertEqual(resting.status, .missing)
        XCTAssertTrue(resting.detailLine.contains("暂无不等于正常"))
        XCTAssertTrue(review.summaryLine.contains("1 部分"))
        XCTAssertTrue(review.summaryLine.contains("4 暂无"))
    }

    func testAnnualReviewEmptyAllMissing() {
        let review = ReportDeepeningPhase2.annualReview(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(review.sections.count, 5)
        XCTAssertTrue(review.sections.allSatisfy { $0.status == .missing })
        XCTAssertTrue(review.summaryLine.contains("0 已齐"))
        XCTAssertTrue(review.summaryLine.contains("5 暂无"))
        XCTAssertTrue(review.sections[4].detailLine.contains("还没有把脉记录"))
    }

    func testAnnualReviewPulseCurrentOnly() {
        let start = calendar.date(from: DateComponents(
            year: 2026, month: 3, day: 1, hour: 12))!
        let sessions = (0..<3).map {
            WeeklyHealthSummary.PulseSession(
                date: calendar.date(byAdding: .day, value: $0 * 30, to: start)!)
        }
        let review = ReportDeepeningPhase2.annualReview(
            .init(pulseSessions: sessions), now: now, calendar: calendar)
        let pulse = review.sections[4]
        XCTAssertEqual(pulse.status, .ready)
        XCTAssertEqual(pulse.currentDays, 3)
        XCTAssertEqual(pulse.previousDays, 0)
        XCTAssertNil(pulse.percentChange)
        XCTAssertTrue(pulse.detailLine.contains("本年至今把脉 3 次"))
        XCTAssertTrue(pulse.detailLine.contains("不算增幅"))
    }

    func testAnnualReviewEarlyJanuaryPartial() {
        let january = calendar.date(from: DateComponents(
            year: 2026, month: 1, day: 2, hour: 12))!
        let review = ReportDeepeningPhase2.annualReview(
            .init(sleepHours: yearSeries(year: 2026, value: 7.5, days: 1)
                  + yearSeries(year: 2025, value: 7.0, days: 1)),
            now: january, calendar: calendar)
        let sleep = review.sections[0]
        XCTAssertEqual(sleep.status, .partial)
        XCTAssertEqual(sleep.currentDays, 1)
        XCTAssertEqual(sleep.previousDays, 1)
        XCTAssertTrue(sleep.detailLine.contains("先不下结论"))
    }
}
