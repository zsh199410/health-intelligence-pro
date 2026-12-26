import XCTest
@testable import HealthCore

final class ECGPhase9Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；上一完整季度为
    /// 2026 年第 3 季度，本季至今为第 4 季度）。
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

    func testClassificationQuarterlyCalendar() {
        // 第 3 季度（90 天窗内只剩季末）：9/25 窦性 + 9/30 房颤
        //   （2 条 2 类，并列按名称升序最多房颤 1 条约占 50%，季内三月 0/0/2）；
        // 第 4 季度至今：10/5、10/12 窦性 + 11/10 房颤 + 12/2、12/18 窦性
        //   （5 条 2 类，最多窦性 4 条约占 80%，季内三月 2/1/2）；
        // 6/30 窗口外、12/25 未来各 1
        let records = [
            record(month: 9, day: 25),
            record(month: 9, day: 30, classification: "房颤"),
            record(month: 10, day: 5), record(month: 10, day: 12),
            record(month: 11, day: 10, classification: "房颤"),
            record(month: 12, day: 2),
            record(month: 12, day: 18, hour: 8),
            record(month: 6, day: 30),
            record(month: 12, day: 25)
        ]
        let result = ECGClassificationQuarterlyCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.count, 2)
        XCTAssertEqual(result.quarters.map(\.count), [2, 5])
        XCTAssertEqual(result.quarters.map(\.classificationCount), [2, 2])
        XCTAssertEqual(result.quarters.map(\.topClassification),
                       ["房颤", "窦性心律"])
        XCTAssertEqual(result.quarters.map(\.topSharePercent), [50, 80])
        XCTAssertEqual(result.quarters.map(\.monthCounts),
                       [[0, 0, 2], [2, 1, 2]])
        XCTAssertEqual(result.quarters.map(\.isCurrentQuarter), [false, true])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.quarters[0].lineText(calendar: calendar)
            .contains("2026年第3季度：2 条 · 2 类 · 最多的是房颤 1 条，约占 50%"))
        XCTAssertTrue(result.quarters[1].lineText(calendar: calendar)
            .contains("本季至今（2026年第4季度）"))
        XCTAssertTrue(result.quarters[1].lineText(calendar: calendar)
            .contains("季内三月 2/1/2 条"))
        XCTAssertTrue(result.summaryLine.contains("两季共 7 条"))
        XCTAssertTrue(result.summaryLine.contains("条数会被明显低估"))
        XCTAssertTrue(result.summaryLine.contains("两季之间不比多少"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
    }

    func testClassificationQuarterlyCalendarEmptyAndBoundary() {
        let empty = ECGClassificationQuarterlyCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.quarters.map(\.count), [0, 0])
        XCTAssertNil(empty.quarters[0].topSharePercent)
        XCTAssertTrue(empty.quarters[0].lineText(calendar: calendar)
            .contains("没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 6/30 窗口外、7/1 上一季首日、9/30 上一季末日、10/1 本季首日
        let boundary = ECGClassificationQuarterlyCalendar.summarize(
            records: [record(month: 6, day: 30), record(month: 7, day: 1),
                      record(month: 9, day: 30), record(month: 10, day: 1)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.quarters.map(\.count), [2, 1])
        XCTAssertEqual(boundary.quarters.map(\.monthCounts),
                       [[1, 0, 1], [1, 0, 0]])
        XCTAssertEqual(boundary.outsideWindowCount, 1)
    }

    func testMeasurementQuarterlyCalendar() {
        // 第 3 季度：9/26 周六、9/30 周三（2 条 2 天，工作日 1 周末 1，
        //   季内三月 0/0/2）；
        // 第 4 季度至今：10/5 周一、10/10 周六、11/3 周二、12/2 周三、
        //   12/18 周五（5 条 5 天，工作日 4 周末 1，季内三月 2/1/2）；
        // 6/30 窗口外、12/25 未来各 1
        let records = [
            record(month: 9, day: 26), record(month: 9, day: 30),
            record(month: 10, day: 5), record(month: 10, day: 10),
            record(month: 11, day: 3), record(month: 12, day: 2),
            record(month: 12, day: 18, hour: 8),
            record(month: 6, day: 30),
            record(month: 12, day: 25)
        ]
        let result = ECGMeasurementQuarterlyCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.count), [2, 5])
        XCTAssertEqual(result.quarters.map(\.measuredDays), [2, 5])
        XCTAssertEqual(result.quarters.map(\.weekdayCount), [1, 4])
        XCTAssertEqual(result.quarters.map(\.weekendCount), [1, 1])
        XCTAssertEqual(result.quarters.map(\.monthCounts),
                       [[0, 0, 2], [2, 1, 2]])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.quarters[1].lineText(calendar: calendar)
            .contains("本季至今（2026年第4季度）：5 条（5 天） · 工作日 4 条 · 周末 1 条"))
        XCTAssertTrue(result.summaryLine.contains("上一完整季度 2 条（2 天）"))
        XCTAssertTrue(result.summaryLine.contains("本季至今 5 条（5 天）"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
    }

    func testMeasurementQuarterlyCalendarEmptyAndCurrentOnly() {
        let empty = ECGMeasurementQuarterlyCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有本季记录：上一季为空，如实列出
        let currentOnly = ECGMeasurementQuarterlyCalendar.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(currentOnly.quarters.map(\.count), [0, 1])
        XCTAssertTrue(currentOnly.quarters[0].lineText(calendar: calendar)
            .contains("2026年第3季度：没有记录"))
        XCTAssertTrue(currentOnly.summaryLine.contains("两季之间不比多少"))
    }
}
