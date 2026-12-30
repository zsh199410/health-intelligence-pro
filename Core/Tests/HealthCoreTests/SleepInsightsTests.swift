import XCTest
@testable import HealthCore

final class SleepInsightsTests: XCTestCase {
    private func day(_ offset: Int, _ minutes: Int, anomalous: Bool = false) -> SleepHistoryDay {
        SleepHistoryDay(date: Date(timeIntervalSince1970: 1_700_000_000 + Double(offset) * 86_400),
                        asleepMinutes: minutes, isAnomalous: anomalous)
    }

    func testStageSharesAndDelta() {
        let summary = SleepSummary(minutesByStage: [.deep: 90, .rem: 108, .core: 282, .awake: 20],
                                   totalAsleepMinutes: 480, minutesAwake: 20)
        let rows = SleepInsights.stageShares(summary: summary)
        let deep = rows.first { $0.stage == .deep }!
        XCTAssertEqual(deep.share, 90.0 / 480.0, accuracy: 0.001)
        XCTAssertEqual(deep.shareText, "19%")
        XCTAssertNotNil(deep.deltaText)
        let awake = rows.first { $0.stage == .awake }!
        XCTAssertEqual(awake.share, 20.0 / 500.0, accuracy: 0.001)
        XCTAssertNil(awake.deltaPoints)
    }

    func testSleepDebtCapsTonightSuggestion() {
        let debt = SleepInsights.sleepDebt(days: [day(0, 360), day(1, 420), day(2, 0), day(3, 300, anomalous: true)],
                                           targetMinutes: 480)
        XCTAssertEqual(debt.recordedDays, 2)
        XCTAssertEqual(debt.debtMinutes, 180)
        XCTAssertEqual(debt.tonightSuggestedMinutes, 540)
        XCTAssertTrue(debt.summaryLine.contains("累计短缺 180 分钟"))
    }

    func testSleepDebtNoRecord() {
        let debt = SleepInsights.sleepDebt(days: [day(0, 0)], targetMinutes: 480)
        XCTAssertEqual(debt.recordedDays, 0)
        XCTAssertTrue(debt.summaryLine.contains("无法估算睡眠债"))
    }

    func testReferenceScoreCapsAndLabel() {
        let summary = SleepSummary(minutesByStage: [.deep: 90, .rem: 108, .core: 282],
                                   totalAsleepMinutes: 480, minutesAwake: 0)
        let score = SleepInsights.referenceScore(summary: summary, targetMinutes: 480,
                                                 regularityChangeMinutes: 20)
        XCTAssertEqual(score.durationPoints, 40)
        XCTAssertEqual(score.regularityPoints, 30)
        XCTAssertLessThanOrEqual(score.total, 100)
        XCTAssertTrue(score.compositionLine.contains("不是苹果的睡眠评分"))
        let missing = SleepInsights.referenceScore(summary: summary, targetMinutes: 480,
                                                   regularityChangeMinutes: nil)
        XCTAssertEqual(missing.regularityPoints, 0)
    }

    func testVitalsComparison() {
        let history = (0..<10).map { Double(60 + $0) }
        XCTAssertEqual(SleepInsights.vitalsComparison(current: 65, history: history).status, .within)
        XCTAssertEqual(SleepInsights.vitalsComparison(current: 80, history: history).status, .above)
        XCTAssertEqual(SleepInsights.vitalsComparison(current: 50, history: history).status, .below)
        XCTAssertEqual(SleepInsights.vitalsComparison(current: 65, history: [60, 61]).status, .insufficient)
    }

    func testMonthCellsMissingIsNilNotZero() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16))!
        let recorded = SleepHistoryDay(date: date, asleepMinutes: 450)
        let cells = SleepInsights.monthCells(monthContaining: date, days: [recorded], calendar: calendar)
        let dated = cells.filter { $0.date != nil }
        XCTAssertEqual(dated.count, 31)
        XCTAssertEqual(dated.first { $0.asleepMinutes != nil }?.asleepMinutes, 450)
        XCTAssertTrue(dated.contains { $0.asleepMinutes == nil })
    }
}
