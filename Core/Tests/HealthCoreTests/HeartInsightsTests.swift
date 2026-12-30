import XCTest
@testable import HealthCore

final class HeartInsightsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 9))!
    }
    private func record(daysAgo: Double, _ classification: String,
                        rate: Double? = 70) -> ECGSummary {
        ECGSummary(id: UUID(), recordedAt: now.addingTimeInterval(-daysAgo * 86400),
                   classification: classification, averageHeartRate: rate)
    }
    private func point(daysAgo: Double, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: now.addingTimeInterval(-daysAgo * 86400), value: value)
    }

    func testClassificationChangeCountsSharesAndDelta() {
        let change = ECGClassificationChange.compare(records: [
            record(daysAgo: 1, "窦性心律"), record(daysAgo: 3, "窦性心律"),
            record(daysAgo: 5, "窦性心律"), record(daysAgo: 2, "记录质量不足"),
            record(daysAgo: 35, "窦性心律"), record(daysAgo: 40, "窦性心律"),
            record(daysAgo: 32, "记录质量不足"), record(daysAgo: 45, "记录质量不足"),
            record(daysAgo: -1, "窦性心律"), record(daysAgo: 90, "窦性心律")
        ], now: now, calendar: calendar)
        XCTAssertEqual(change.recentTotal, 4)
        XCTAssertEqual(change.priorTotal, 4)
        XCTAssertTrue(change.isComparable)
        XCTAssertEqual(change.rows.map(\.classification), ["窦性心律", "记录质量不足"])
        XCTAssertEqual(change.rows[0].shareDeltaPoints ?? 0, 25, accuracy: 0.001)
        XCTAssertEqual(change.rows[0].lineText, "近窗口 3 条 · 前窗口 2 条 · 占比升 25 个百分点")
        XCTAssertEqual(change.rows[1].lineText, "近窗口 1 条 · 前窗口 2 条 · 占比降 25 个百分点")
    }

    func testClassificationChangePriorEmptyNotComparable() {
        let change = ECGClassificationChange.compare(records: [
            record(daysAgo: 1, "窦性心律")
        ], now: now, calendar: calendar)
        XCTAssertFalse(change.isComparable)
        XCTAssertNil(change.rows[0].priorShare)
        XCTAssertNil(change.rows[0].shareDeltaPoints)
        XCTAssertEqual(change.rows[0].lineText, "近窗口 1 条 · 前窗口 0 条")
        XCTAssertTrue(change.summaryLine.contains("无从比较"))
    }

    func testClassificationChangeBothEmpty() {
        let change = ECGClassificationChange.compare(records: [], now: now, calendar: calendar)
        XCTAssertEqual(change.recentTotal, 0)
        XCTAssertTrue(change.rows.isEmpty)
        XCTAssertTrue(change.summaryLine.contains("不代表心脏正常"))
    }

    func testCadenceMedianGapAndRecency() {
        let cadence = ECGMeasurementCadence.summarize(records: [
            record(daysAgo: 1, "窦性心律"), record(daysAgo: 4, "窦性心律"),
            record(daysAgo: 10, "窦性心律"), record(daysAgo: 11, "窦性心律"),
            record(daysAgo: 200, "窦性心律")
        ], now: now, calendar: calendar)
        XCTAssertEqual(cadence.count, 4)
        XCTAssertEqual(cadence.medianIntervalDays ?? 0, 3, accuracy: 0.001)
        XCTAssertEqual(cadence.longestGapDays ?? 0, 6, accuracy: 0.001)
        XCTAssertEqual(cadence.lineText,
                       "最近 90 天测了 4 次 · 间隔中位数 3.0 天 · 最长空档 6 天 · 最近一次在 1 天前。")
    }

    func testCadenceSingleRecord() {
        let cadence = ECGMeasurementCadence.summarize(records: [
            record(daysAgo: 0.5, "窦性心律")
        ], now: now, calendar: calendar)
        XCTAssertNil(cadence.medianIntervalDays)
        XCTAssertEqual(cadence.lineText, "最近 90 天测了 1 次 · 最近一次在今天。")
    }

    func testECGHeartRateHistory() {
        let history = ECGHeartRateHistory.summarize(records: [
            record(daysAgo: 1, "窦性心律", rate: 72),
            record(daysAgo: 3, "窦性心律", rate: 68),
            record(daysAgo: 5, "记录质量不足", rate: nil),
            record(daysAgo: 10, "窦性心律", rate: 80)
        ], now: now, calendar: calendar)
        XCTAssertEqual(history.ratedCount, 3)
        XCTAssertEqual(history.unratedCount, 1)
        XCTAssertEqual(history.latestRate ?? 0, 72, accuracy: 0.001)
        XCTAssertEqual(history.medianRate ?? 0, 72, accuracy: 0.001)
        XCTAssertTrue(history.lineText.contains("范围 68–80 次/分"))
        XCTAssertTrue(history.lineText.contains("1 条未提供"))
    }

    func testDailyHeartRateBands() {
        let bands = DailyHeartRateBands.summarize(points: [
            point(daysAgo: 5, 58), point(daysAgo: 4, 65), point(daysAgo: 3, 72),
            point(daysAgo: 2, 85), point(daysAgo: 1, 102),
            point(daysAgo: 6, 0), point(daysAgo: -1, 70)
        ], now: now)
        XCTAssertEqual(bands.recordedDays, 5)
        XCTAssertEqual(bands.bands.map(\.dayCount), [1, 2, 1, 1])
        XCTAssertEqual(bands.bands[1].lineText, "2 天 · 占 40%")
        XCTAssertEqual(bands.medianDailyRate ?? 0, 72, accuracy: 0.001)
        XCTAssertEqual(bands.latestDailyRate ?? 0, 102, accuracy: 0.001)
        XCTAssertTrue(bands.summaryLine.contains("不是运动区间"))
    }

    func testDailyHeartRateBandsEmpty() {
        let bands = DailyHeartRateBands.summarize(points: [], now: now)
        XCTAssertEqual(bands.recordedDays, 0)
        XCTAssertNil(bands.medianDailyRate)
        XCTAssertTrue(bands.summaryLine.contains("不代表心率正常"))
    }

    func testHeartRateRecoverySummary() {
        let summary = HeartRateRecoverySummary.summarize(points: [
            point(daysAgo: 9, 18), point(daysAgo: 4, 22), point(daysAgo: 1, 26)
        ], now: now)
        XCTAssertEqual(summary.recordedDays, 3)
        XCTAssertEqual(summary.latestVsMedian ?? 0, 4, accuracy: 0.001)
        XCTAssertTrue(summary.lineText.contains("比平常高 4 次/分"))
        XCTAssertTrue(summary.lineText.contains("不套外部标准"))
    }

    func testHeartRateRecoveryKeepsNegativeAndEmptyText() {
        let summary = HeartRateRecoverySummary.summarize(points: [
            point(daysAgo: 3, -2), point(daysAgo: 1, 10)
        ], now: now)
        XCTAssertEqual(summary.recordedDays, 2)
        XCTAssertEqual(summary.medianValue ?? 0, 4, accuracy: 0.001)
        let empty = HeartRateRecoverySummary.summarize(points: [], now: now)
        XCTAssertNil(empty.latestValue)
        XCTAssertTrue(empty.lineText.contains("不代表恢复不好"))
    }
}
