import XCTest
@testable import HealthCore

final class StressAnalysisTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testWeekWindowExcludesOlderAndFuture() {
        // 2026-12-16 是周三；周窗口含 12-10…12-16。
        let points = [
            TrendPoint(recordedAt: date(2026, 12, 9), value: 10),
            TrendPoint(recordedAt: date(2026, 12, 10), value: 20),
            TrendPoint(recordedAt: date(2026, 12, 16), value: 40),
            TrendPoint(recordedAt: date(2026, 12, 17), value: 99)
        ]
        let summary = StressAnalysis.summarize(
            points: points, range: .week, now: date(2026, 12, 16, 20), calendar: calendar)
        XCTAssertEqual(summary.recordedDays, 2)
        XCTAssertEqual(summary.median, 30)
        XCTAssertEqual(summary.lowest?.value, 20)
        XCTAssertEqual(summary.highest?.value, 40)
    }

    func testSameDayMultiplePointsUseDailyMedian() {
        let points = [
            TrendPoint(recordedAt: date(2026, 12, 15, 8), value: 10),
            TrendPoint(recordedAt: date(2026, 12, 15, 20), value: 30),
            TrendPoint(recordedAt: date(2026, 12, 16), value: 50)
        ]
        let summary = StressAnalysis.summarize(
            points: points, range: .week, now: date(2026, 12, 16, 20), calendar: calendar)
        XCTAssertEqual(summary.recordedDays, 2)
        XCTAssertEqual(summary.median, 35)
    }

    func testWeekdayMediansAndMostTired() {
        // 2026-12-07 周一、12-08 周二、12-14 周一、12-15 周二。
        let points = [
            TrendPoint(recordedAt: date(2026, 12, 7), value: 30),
            TrendPoint(recordedAt: date(2026, 12, 14), value: 34),
            TrendPoint(recordedAt: date(2026, 12, 8), value: 50),
            TrendPoint(recordedAt: date(2026, 12, 15), value: 54)
        ]
        let summary = StressAnalysis.summarize(
            points: points, range: .month, now: date(2026, 12, 16, 20), calendar: calendar)
        XCTAssertEqual(summary.weekdays[0].name, "周一")
        XCTAssertEqual(summary.weekdays[0].median, 32)
        XCTAssertEqual(summary.weekdays[1].median, 52)
        // HRV 越低越累 → 周一；静息心率越高越累 → 周二。
        XCTAssertEqual(StressAnalysis.mostTiredWeekday(summary, lowerIsTired: true)?.name, "周一")
        XCTAssertEqual(StressAnalysis.mostTiredWeekday(summary, lowerIsTired: false)?.name, "周二")
    }

    func testMostTiredNeedsTwoDaysPerWeekday() {
        let points = [
            TrendPoint(recordedAt: date(2026, 12, 14), value: 30),
            TrendPoint(recordedAt: date(2026, 12, 15), value: 50)
        ]
        let summary = StressAnalysis.summarize(
            points: points, range: .month, now: date(2026, 12, 16, 20), calendar: calendar)
        XCTAssertNil(StressAnalysis.mostTiredWeekday(summary, lowerIsTired: true))
    }

    func testHourBuckets() {
        let hours = [
            StressHourInput(hourStart: date(2026, 12, 16, 2), hrvMedian: 60, heartRateMedian: 55),
            StressHourInput(hourStart: date(2026, 12, 16, 4), hrvMedian: 70, heartRateMedian: 57),
            StressHourInput(hourStart: date(2026, 12, 16, 14), hrvMedian: 40, heartRateMedian: 80)
        ]
        let buckets = StressAnalysis.hourBuckets(hours: hours, calendar: calendar)
        XCTAssertEqual(buckets.count, 4)
        XCTAssertEqual(buckets[0].name, "凌晨")
        XCTAssertEqual(buckets[0].hrvMedian, 65)
        XCTAssertEqual(buckets[0].heartRateMedian, 56)
        XCTAssertNil(buckets[1].heartRateMedian)
        XCTAssertEqual(buckets[1].sampleHours, 0)
        XCTAssertEqual(buckets[2].heartRateMedian, 80)
    }

    func testExportTextStatesEstimateBasis() {
        let points = (0..<14).map { offset in
            TrendPoint(recordedAt: date(2026, 12, 3 + offset), value: Double(40 + offset))
        }
        let summary = StressAnalysis.summarize(
            points: points, range: .month, now: date(2026, 12, 16, 20), calendar: calendar)
        let text = StressAnalysis.exportText(
            metricName: "HRV", unit: "毫秒", summary: summary,
            buckets: StressAnalysis.hourBuckets(hours: [], calendar: calendar),
            lowerIsTired: true)
        XCTAssertTrue(text.contains("中位数"))
        XCTAssertTrue(text.contains("不是压力诊断"))
        XCTAssertTrue(text.contains("缺失日不补零"))
    }
}
