import XCTest
@testable import HealthCore

final class ECGPhase10Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；上一个完整自然年为
    /// 2025 年，本年至今为 2026 年）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func record(year: Int = 2026, month: Int, day: Int,
                        hour: Int = 20,
                        classification: String = "窦性心律") -> ECGSummary {
        ECGSummary(id: UUID(),
                   recordedAt: calendar.date(from: DateComponents(
                       year: year, month: month, day: day, hour: hour))!,
                   classification: classification,
                   averageHeartRate: 70)
    }

    func testClassificationAnnualCalendar() {
        // 2025 年（90 天窗外，只剩年末两条）：12/30 窦性 + 12/31 房颤
        //   （2 条 2 类，并列按名称升序最多房颤 1 条约占 50%，年内四季 0/0/0/2）；
        // 2026 年至今：1/5、4/12 窦性 + 7/10 房颤 + 10/2、12/18 窦性
        //   （5 条 2 类，最多窦性 4 条约占 80%，年内四季 1/1/1/2）；
        // 2024/12/31 窗口外、2026/12/25 未来各 1
        let records = [
            record(year: 2025, month: 12, day: 30),
            record(year: 2025, month: 12, day: 31, classification: "房颤"),
            record(month: 1, day: 5), record(month: 4, day: 12),
            record(month: 7, day: 10, classification: "房颤"),
            record(month: 10, day: 2),
            record(month: 12, day: 18, hour: 8),
            record(year: 2024, month: 12, day: 31),
            record(month: 12, day: 25)
        ]
        let result = ECGClassificationAnnualCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.years.count, 2)
        XCTAssertEqual(result.years.map(\.count), [2, 5])
        XCTAssertEqual(result.years.map(\.classificationCount), [2, 2])
        XCTAssertEqual(result.years.map(\.topClassification),
                       ["房颤", "窦性心律"])
        XCTAssertEqual(result.years.map(\.topSharePercent), [50, 80])
        XCTAssertEqual(result.years.map(\.quarterCounts),
                       [[0, 0, 0, 2], [1, 1, 1, 2]])
        XCTAssertEqual(result.years.map(\.isCurrentYear), [false, true])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.years[0].lineText(calendar: calendar)
            .contains("2025年：2 条 · 2 类 · 最多的是房颤 1 条，约占 50%"))
        XCTAssertTrue(result.years[1].lineText(calendar: calendar)
            .contains("本年至今（2026年）"))
        XCTAssertTrue(result.years[1].lineText(calendar: calendar)
            .contains("年内四季 1/1/1/2 条"))
        XCTAssertTrue(result.summaryLine.contains("两年共 7 条"))
        XCTAssertTrue(result.summaryLine.contains("条数会被明显低估甚至为零"))
        XCTAssertTrue(result.summaryLine.contains("两年之间不比多少"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
    }

    func testClassificationAnnualCalendarEmptyAndBoundary() {
        let empty = ECGClassificationAnnualCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.years.map(\.count), [0, 0])
        XCTAssertNil(empty.years[0].topSharePercent)
        XCTAssertTrue(empty.years[0].lineText(calendar: calendar)
            .contains("没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 2024/12/31 窗口外、2025/1/1 上一年首日、2025/12/31 上一年末日、
        // 2026/1/1 本年首日
        let boundary = ECGClassificationAnnualCalendar.summarize(
            records: [record(year: 2024, month: 12, day: 31),
                      record(year: 2025, month: 1, day: 1),
                      record(year: 2025, month: 12, day: 31),
                      record(month: 1, day: 1)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.years.map(\.count), [2, 1])
        XCTAssertEqual(boundary.years.map(\.quarterCounts),
                       [[1, 0, 0, 1], [1, 0, 0, 0]])
        XCTAssertEqual(boundary.outsideWindowCount, 1)
    }

    func testMeasurementAnnualCalendar() {
        // 2025 年：12/27 周六、12/31 周三（2 条 2 天，工作日 1 周末 1，
        //   年内四季 0/0/0/2）；
        // 2026 年至今：1/5 周一、4/11 周六、7/7 周二、10/2 周五、
        //   12/18 周五（5 条 5 天，工作日 4 周末 1，年内四季 1/1/1/2）；
        // 2024/12/31 窗口外、2026/12/25 未来各 1
        let records = [
            record(year: 2025, month: 12, day: 27),
            record(year: 2025, month: 12, day: 31),
            record(month: 1, day: 5), record(month: 4, day: 11),
            record(month: 7, day: 7), record(month: 10, day: 2),
            record(month: 12, day: 18, hour: 8),
            record(year: 2024, month: 12, day: 31),
            record(month: 12, day: 25)
        ]
        let result = ECGMeasurementAnnualCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.years.map(\.count), [2, 5])
        XCTAssertEqual(result.years.map(\.measuredDays), [2, 5])
        XCTAssertEqual(result.years.map(\.weekdayCount), [1, 4])
        XCTAssertEqual(result.years.map(\.weekendCount), [1, 1])
        XCTAssertEqual(result.years.map(\.quarterCounts),
                       [[0, 0, 0, 2], [1, 1, 1, 2]])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.years[1].lineText(calendar: calendar)
            .contains("本年至今（2026年）：5 条（5 天） · 工作日 4 条 · 周末 1 条"))
        XCTAssertTrue(result.summaryLine.contains("上一年 2 条（2 天）"))
        XCTAssertTrue(result.summaryLine.contains("本年至今 5 条（5 天）"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
    }

    func testMeasurementAnnualCalendarEmptyAndCurrentOnly() {
        let empty = ECGMeasurementAnnualCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有本年记录：上一年为空，如实列出
        let currentOnly = ECGMeasurementAnnualCalendar.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(currentOnly.years.map(\.count), [0, 1])
        XCTAssertTrue(currentOnly.years[0].lineText(calendar: calendar)
            .contains("2025年：没有记录"))
        XCTAssertTrue(currentOnly.summaryLine.contains("两年之间不比多少"))
    }
}
