import XCTest
@testable import HealthCore

final class ECGPhase5Tests: XCTestCase {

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

    func testWeeklyCalendarCountsAndComparison() {
        // 8 个完整周自 10 月 19 日周一起：首周 2 条（周一+周日），
        // 11 月 30 日起一周 3 条，12 月 7 日起一周 4 条；本周 2 条；未来 1 条排除
        let records = [
            record(month: 10, day: 19), record(month: 10, day: 25),
            record(month: 11, day: 30), record(month: 12, day: 1),
            record(month: 12, day: 2),
            record(month: 12, day: 7), record(month: 12, day: 8),
            record(month: 12, day: 9), record(month: 12, day: 10),
            record(month: 12, day: 14), record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25)
        ]
        let result = ECGMeasurementWeeklyCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.count), [2, 0, 0, 0, 0, 0, 3, 4, 2])
        XCTAssertEqual(result.weeks.first?.weekdayCount, 1)
        XCTAssertEqual(result.weeks.first?.weekendCount, 1)
        XCTAssertEqual(result.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(result.totalCount, 11)
        // 10 月 25 日到 11 月 30 日相隔 36 天，为最长间隔
        XCTAssertEqual(result.longestGapDays, 36)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近 4 个完整周有测 7 天，此前 4 周 2 天"))
        XCTAssertTrue(result.summaryLine.contains("相邻两次最长间隔 36 天"))
        XCTAssertTrue(result.summaryLine.contains("不评价测得够不够"))
        XCTAssertTrue(result.weeks[1].lineText(calendar: calendar)
            .contains("没有记录"))
    }

    func testWeeklyCalendarEmptyAndSingle() {
        let empty = ECGMeasurementWeeklyCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.longestGapDays)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        let single = ECGMeasurementWeeklyCalendar.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(single.totalCount, 1)
        XCTAssertNil(single.longestGapDays)
        XCTAssertTrue(single.summaryLine.contains(
            "近 4 个完整周有测 0 天，此前 4 周 0 天") == false)
        XCTAssertTrue(single.summaryLine.contains("8 个完整周都没有测量"))
    }

    func testAgeDistributionBucketsAndOrder() {
        // 窦性：今天、6 天前、30 天前、90 天前；房颤：7 天前、29 天前；未来排除
        let records = [
            record(month: 12, day: 18, hour: 8), record(month: 12, day: 12),
            record(month: 11, day: 18), record(month: 9, day: 19),
            record(month: 12, day: 11, classification: "房颤"),
            record(month: 11, day: 19, classification: "房颤"),
            record(month: 12, day: 25)
        ]
        let result = ECGClassificationAgeDistribution.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.totalCount, 6)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.rows.map(\.classification), ["窦性心律", "房颤"])
        let sinus = result.rows[0]
        XCTAssertEqual(sinus.count, 4)
        XCTAssertEqual(sinus.latestAgeDays, 0)
        XCTAssertEqual(sinus.recentCount, 2)
        XCTAssertEqual(sinus.monthCount, 0)
        XCTAssertEqual(sinus.quarterCount, 1)
        XCTAssertEqual(sinus.olderCount, 1)
        let afib = result.rows[1]
        XCTAssertEqual(afib.latestAgeDays, 7)
        XCTAssertEqual(afib.recentCount, 0)
        XCTAssertEqual(afib.monthCount, 2)
        XCTAssertEqual(result.medianLatestAgeDays ?? -1, 3.5, accuracy: 0.001)
        XCTAssertTrue(result.summaryLine.contains("最近一条是窦性心律（今天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "最久没再出现的是房颤（最近一条 7 天前）"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(sinus.lineText.contains("最近一条是今天"))
    }

    func testAgeDistributionEmpty() {
        let result = ECGClassificationAgeDistribution.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(result.totalCount, 0)
        XCTAssertTrue(result.rows.isEmpty)
        XCTAssertNil(result.medianLatestAgeDays)
        XCTAssertTrue(result.summaryLine.contains("没有记录不代表心脏正常"))
    }
}
