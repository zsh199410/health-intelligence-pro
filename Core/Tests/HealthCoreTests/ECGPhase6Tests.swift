import XCTest
@testable import HealthCore

final class ECGPhase6Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，本周自 12 月 14 日周一起）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func record(month: Int, day: Int, hour: Int = 20,
                        classification: String = "窦性心律") -> ECGSummary {
        ECGSummary(id: UUID(),
                   recordedAt: calendar.date(from: DateComponents(
                       year: 2026, month: month, day: day, hour: hour))!,
                   classification: classification,
                   averageHeartRate: 70)
    }

    func testClassificationWeeklyCalendarComposition() {
        // 8 个完整周自 10 月 19 日周一起：首周窦性+房颤各 1 条（并列取名称升序房颤），
        // 11 月 30 日起一周窦性 2+房颤 1，12 月 7 日起一周窦性 4 条；
        // 本周房颤+窦性各 1 条；未来 1 条排除
        let records = [
            record(month: 10, day: 19),
            record(month: 10, day: 25, classification: "房颤"),
            record(month: 11, day: 30), record(month: 12, day: 1),
            record(month: 12, day: 2, classification: "房颤"),
            record(month: 12, day: 7), record(month: 12, day: 8),
            record(month: 12, day: 9), record(month: 12, day: 10),
            record(month: 12, day: 14, classification: "房颤"),
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25)
        ]
        let result = ECGClassificationWeeklyCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.count), [2, 0, 0, 0, 0, 0, 3, 4, 2])
        XCTAssertEqual(result.weeks.map(\.distinctClassifications),
                       [2, 0, 0, 0, 0, 0, 2, 1, 2])
        XCTAssertEqual(result.weeks[0].topClassification, "房颤")
        XCTAssertEqual(result.weeks[0].topSharePercent, 50)
        XCTAssertEqual(result.weeks[6].topClassification, "窦性心律")
        XCTAssertEqual(result.weeks[6].topCount, 2)
        XCTAssertEqual(result.weeks[6].topSharePercent, 67)
        XCTAssertEqual(result.weeks[7].topSharePercent, 100)
        XCTAssertNil(result.weeks[1].topClassification)
        XCTAssertEqual(result.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(result.totalCount, 11)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近 4 个完整周共 7 条，此前 4 周 2 条"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.weeks[1].lineText(calendar: calendar)
            .contains("没有记录"))
        XCTAssertTrue(result.weeks[6].lineText(calendar: calendar)
            .contains("最多是窦性心律 2 条（约 67%）"))
    }

    func testClassificationWeeklyCalendarEmptyAndCurrentOnly() {
        let empty = ECGClassificationWeeklyCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        let currentOnly = ECGClassificationWeeklyCalendar.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(currentOnly.totalCount, 1)
        XCTAssertTrue(currentOnly.summaryLine.contains(
            "8 个完整周都没有测量，先不比较构成"))
    }

    func testMeasurementAgeDistributionBuckets() {
        // 年龄：0、6、7、29、30、90 天各一条；未来排除
        let records = [
            record(month: 12, day: 18, hour: 8), record(month: 12, day: 12),
            record(month: 12, day: 11, classification: "房颤"),
            record(month: 11, day: 19, classification: "房颤"),
            record(month: 11, day: 18), record(month: 9, day: 19),
            record(month: 12, day: 25)
        ]
        let result = ECGMeasurementAgeDistribution.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.totalCount, 6)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.buckets.map(\.count), [2, 2, 1, 1])
        XCTAssertEqual(result.buckets.map(\.sharePercent), [33, 33, 17, 17])
        XCTAssertEqual(result.latestAgeDays, 0)
        // 年龄排序 [0, 6, 7, 29, 30, 90]，中位数 (7+29)/2 = 18
        XCTAssertEqual(result.medianAgeDays ?? -1, 18, accuracy: 0.001)
        XCTAssertTrue(result.summaryLine.contains("最近一条是今天"))
        XCTAssertTrue(result.summaryLine.contains("近 30 天 4 条（约 67%）"))
        XCTAssertTrue(result.summaryLine.contains("记录年龄中位数 18 天"))
        XCTAssertTrue(result.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertEqual(result.buckets[0].lineText, "2 条 · 约 33%")
    }

    func testMeasurementAgeDistributionEmptyAndStale() {
        let empty = ECGMeasurementAgeDistribution.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.buckets.map(\.count), [0, 0, 0, 0])
        XCTAssertNil(empty.medianAgeDays)
        XCTAssertNil(empty.latestAgeDays)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有一条 30 天前的记录
        let stale = ECGMeasurementAgeDistribution.summarize(
            records: [record(month: 11, day: 18)],
            now: now, calendar: calendar)
        XCTAssertEqual(stale.latestAgeDays, 30)
        XCTAssertEqual(stale.buckets.map(\.count), [0, 0, 1, 0])
        XCTAssertTrue(stale.summaryLine.contains("最近一条 30 天前"))
        XCTAssertTrue(stale.summaryLine.contains("近 30 天 0 条（约 0%）"))
    }
}
