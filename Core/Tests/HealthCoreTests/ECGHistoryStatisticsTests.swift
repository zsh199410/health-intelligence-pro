import XCTest
@testable import HealthCore

final class ECGHistoryStatisticsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 9))!
    }
    private func record(daysAgo: Double, _ classification: String) -> ECGSummary {
        ECGSummary(id: UUID(), recordedAt: now.addingTimeInterval(-daysAgo * 86400),
                   classification: classification, averageHeartRate: 70)
    }

    func testCountsSharesAndOrdering() {
        let stats = ECGHistoryStatistics.summarize(records: [
            record(daysAgo: 1, "窦性心律"), record(daysAgo: 3, "窦性心律"),
            record(daysAgo: 5, "窦性心律"), record(daysAgo: 2, "记录质量不足")
        ], now: now, calendar: calendar)
        XCTAssertEqual(stats.totalCount, 4)
        XCTAssertEqual(stats.rows.map(\.classification), ["窦性心律", "记录质量不足"])
        XCTAssertEqual(stats.rows[0].countText, "3 条")
        XCTAssertEqual(stats.rows[0].shareText, "占 75%")
        XCTAssertEqual(stats.rows[1].lineText, "1 条 · 占 25%")
    }

    func testWindowExcludesOlderThan90DaysAndFuture() {
        let stats = ECGHistoryStatistics.summarize(records: [
            record(daysAgo: 89, "窦性心律"), record(daysAgo: 120, "窦性心律"),
            record(daysAgo: -1, "窦性心律")
        ], now: now, calendar: calendar)
        XCTAssertEqual(stats.totalCount, 1)
    }

    func testLatestAgeAndInterval() {
        let stats = ECGHistoryStatistics.summarize(records: [
            record(daysAgo: 3, "窦性心律"), record(daysAgo: 10, "窦性心律")
        ], now: now, calendar: calendar)
        XCTAssertEqual(stats.latestAgeText, "3 天前")
        XCTAssertEqual(stats.latestIntervalText, "相隔 7.0 天")
        XCTAssertTrue(stats.summaryLine.contains("共 2 条"))
        XCTAssertTrue(stats.summaryLine.contains("不作诊断"))
    }

    func testEmptyAndSingleRecord() {
        let empty = ECGHistoryStatistics.summarize(records: [], now: now, calendar: calendar)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertNil(empty.latestAgeText)
        XCTAssertTrue(empty.summaryLine.contains("不代表心脏正常"))

        let single = ECGHistoryStatistics.summarize(
            records: [record(daysAgo: 0.02, "窦性心律")], now: now, calendar: calendar)
        XCTAssertEqual(single.latestAgeText, "28 分钟前")
        XCTAssertNil(single.latestIntervalText)
    }

    func testPulseComparisonSignedDifferenceAndGap() {
        let comparison = ECGPulseComparison.compare(
            ecgRate: 72, ecgDate: now, pulseRate: 78,
            pulseDate: now.addingTimeInterval(2 * 86400))
        XCTAssertEqual(comparison?.differenceText, "把脉高 6 次/分")
        XCTAssertEqual(comparison?.timeGapText, "相隔 2 天")
        XCTAssertTrue(comparison?.noteText.contains("不代表谁测错了") ?? false)

        let lower = ECGPulseComparison.compare(
            ecgRate: 80, ecgDate: now, pulseRate: 75, pulseDate: now)
        XCTAssertEqual(lower?.differenceText, "把脉低 5 次/分")
        XCTAssertNil(ECGPulseComparison.compare(
            ecgRate: 0, ecgDate: now, pulseRate: 75, pulseDate: now))
    }
}
