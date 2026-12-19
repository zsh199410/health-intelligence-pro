import XCTest
@testable import HealthCore

final class ECGPhase8Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；完整月为 10、11 月，
    /// 本月至今为 12 月）。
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

    func testClassificationMonthlyCalendar() {
        // 10 月：窦性 3 + 房颤 1（4 条 2 类，最多窦性约占 75%）；
        // 11 月：窦性 1 + 房颤 2 + 心率过高 1（4 条 3 类，最多房颤约占 50%）；
        // 12 月至今：窦性 2；9/30 窗口外、12/25 未来各 1
        let records = [
            record(month: 10, day: 5), record(month: 10, day: 12),
            record(month: 10, day: 20),
            record(month: 10, day: 25, classification: "房颤"),
            record(month: 11, day: 3),
            record(month: 11, day: 10, classification: "房颤"),
            record(month: 11, day: 17, classification: "房颤"),
            record(month: 11, day: 24, classification: "心率过高"),
            record(month: 12, day: 2),
            record(month: 12, day: 18, hour: 8),
            record(month: 9, day: 30),
            record(month: 12, day: 25)
        ]
        let result = ECGClassificationMonthlyCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 3)
        XCTAssertEqual(result.months.map(\.count), [4, 4, 2])
        XCTAssertEqual(result.months.map(\.classificationCount), [2, 3, 1])
        XCTAssertEqual(result.months.map(\.topClassification),
                       ["窦性心律", "房颤", "窦性心律"])
        XCTAssertEqual(result.months.map(\.topSharePercent), [75, 50, 100])
        XCTAssertEqual(result.months.map(\.isCurrentMonth),
                       [false, false, true])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months[0].lineText(calendar: calendar)
            .contains("2026年10月：4 条 · 2 类 · 最多的是窦性心律 3 条，约占 75%"))
        XCTAssertTrue(result.months[2].lineText(calendar: calendar)
            .contains("本月至今（2026年12月）"))
        XCTAssertTrue(result.summaryLine.contains("三个月共 10 条"))
        XCTAssertTrue(result.summaryLine.contains(
            "上个完整月出现的类数比此前那个月多 1 类"))
        XCTAssertTrue(result.summaryLine.contains(
            "最多的一类占比约 50%，比此前那个月的约 75% 低约 25 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("本月至今 2 条"))
        XCTAssertTrue(result.summaryLine.contains("条数可能被低估"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
    }

    func testClassificationMonthlyCalendarEmptyAndBoundary() {
        let empty = ECGClassificationMonthlyCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.months.map(\.count), [0, 0, 0])
        XCTAssertNil(empty.months[0].topSharePercent)
        XCTAssertTrue(empty.months[0].lineText(calendar: calendar)
            .contains("没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 10/1 首月第一天计入、9/30 窗口外、11/30 末完整月、12/1 本月
        let boundary = ECGClassificationMonthlyCalendar.summarize(
            records: [record(month: 9, day: 30), record(month: 10, day: 1),
                      record(month: 11, day: 30), record(month: 12, day: 1)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.months.map(\.count), [1, 1, 1])
        XCTAssertEqual(boundary.outsideWindowCount, 1)
        XCTAssertTrue(boundary.summaryLine.contains("出现的类数一样多（1 类）"))
    }

    func testMeasurementMonthlyCalendar() {
        // 10 月：10/5 周一、10/10 周六、10/11 周日、10/20 周二
        //       （4 条 4 天，工作日 2 周末 2，上半月 3 下半月 1；10/5、10/10、10/11 均 ≤15 日）；
        // 11 月：11/3、11/10、11/17 均周二（3 条 3 天，上半月 2 下半月 1）；
        // 12 月至今：12/2 周三、12/18 周五（2 条 2 天）；
        // 9/30 窗口外、12/25 未来各 1
        let records = [
            record(month: 10, day: 5), record(month: 10, day: 10),
            record(month: 10, day: 11), record(month: 10, day: 20),
            record(month: 11, day: 3), record(month: 11, day: 10),
            record(month: 11, day: 17),
            record(month: 12, day: 2),
            record(month: 12, day: 18, hour: 8),
            record(month: 9, day: 30),
            record(month: 12, day: 25)
        ]
        let result = ECGMeasurementMonthlyCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.count), [4, 3, 2])
        XCTAssertEqual(result.months.map(\.measuredDays), [4, 3, 2])
        XCTAssertEqual(result.months.map(\.weekdayCount), [2, 3, 2])
        XCTAssertEqual(result.months.map(\.weekendCount), [2, 0, 0])
        XCTAssertEqual(result.months.map(\.firstHalfCount), [3, 2, 1])
        XCTAssertEqual(result.months.map(\.secondHalfCount), [1, 1, 1])
        XCTAssertEqual(result.totalCount, 9)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months[0].lineText(calendar: calendar)
            .contains("2026年10月：4 条（4 天） · 工作日 2 条 · 周末 2 条"))
        XCTAssertTrue(result.summaryLine.contains(
            "上个完整月条数比此前那个月少 1 条，有测天数少 1 天"))
        XCTAssertTrue(result.summaryLine.contains("本月至今 2 条（2 天）"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
    }

    func testMeasurementMonthlyCalendarEmptyAndOneMonthOnly() {
        let empty = ECGMeasurementMonthlyCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有本月记录：完整月为空，先不比较
        let currentOnly = ECGMeasurementMonthlyCalendar.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(currentOnly.months.map(\.count), [0, 0, 1])
        XCTAssertTrue(currentOnly.summaryLine.contains("先不比较条数"))
        XCTAssertTrue(currentOnly.months[1].lineText(calendar: calendar)
            .contains("2026年11月：没有记录"))
    }
}
