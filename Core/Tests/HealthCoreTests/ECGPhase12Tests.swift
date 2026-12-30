import XCTest
@testable import HealthCore

final class ECGPhase12Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；近 90 个完整日为
    /// 9 月 19 日至 12 月 17 日，今天不进窗口；窗口内工作日 64 天、
    /// 周末 26 天，`date` 已核 9/19 周六、12/11 周五、12/12 周六、
    /// 12/13 周日、12/14 周一、12/17 周四）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func record(month: Int, day: Int, hour: Int,
                        minute: Int = 0,
                        classification: String = "窦性心律") -> ECGSummary {
        ECGSummary(id: UUID(),
                   recordedAt: calendar.date(from: DateComponents(
                       year: 2026, month: month, day: day,
                       hour: hour, minute: minute))!,
                   classification: classification,
                   averageHeartRate: 70)
    }

    func testClassificationWeekdayWeekendCalendar() {
        // 工作日：12/17 周四、12/16 周三、12/14 周一窦性 + 12/15 周二房颤
        //   （4 条 2 类，最多窦性 3 条约占该边 75%，占全部 57%）；
        // 周末：12/13 周日、12/12 周六房颤 + 12/6 周日窦性
        //   （3 条 2 类，最多房颤 2 条约占该边 67%，占全部 43%）；
        // 9/18 窗口外、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 12, day: 17, hour: 8),
            record(month: 12, day: 16, hour: 9),
            record(month: 12, day: 15, hour: 10, classification: "房颤"),
            record(month: 12, day: 14, hour: 12),
            record(month: 12, day: 13, hour: 17, classification: "房颤"),
            record(month: 12, day: 12, hour: 18, classification: "房颤"),
            record(month: 12, day: 6, hour: 8),
            record(month: 9, day: 18, hour: 8),
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25, hour: 8)
        ]
        let result = ECGClassificationWeekdayWeekendCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.sides.map(\.label), ["工作日", "周末"])
        XCTAssertEqual(result.sides.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.sides.map(\.count), [4, 3])
        XCTAssertEqual(result.sides.map(\.classificationCount), [2, 2])
        XCTAssertEqual(result.sides.map(\.topClassification),
                       ["窦性心律", "房颤"])
        XCTAssertEqual(result.sides.map(\.sharePercent), [57, 43])
        XCTAssertEqual(result.sides.map(\.topSharePercent), [75, 67])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.sides[0].lineText
            .contains("工作日（周一至周五）：4 条 · 占全部 57% · 2 类 · 最多的是窦性心律 3 条，约占该边 75%"))
        XCTAssertTrue(result.sides[1].lineText
            .contains("周末（周六、周日）：3 条"))
        XCTAssertTrue(result.summaryLine
            .contains("近 90 个完整日共 7 条（工作日 64 天、周末 26 天）"))
        XCTAssertTrue(result.summaryLine.contains("法定节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains("条数不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
    }

    func testClassificationWeekdayWeekendBoundaryEmptyAndMissing() {
        // 星期与窗口边界：9/19 周六窗口首日周末、12/11 周五 23:59 工作日、
        // 12/12 周六 00:00 周末、12/13 周日 23:59 周末、
        // 12/14 周一 00:00 工作日；9/18 23:59 窗口外、12/18 00:00 今天
        let boundary = ECGClassificationWeekdayWeekendCalendar.summarize(
            records: [record(month: 9, day: 19, hour: 6),
                      record(month: 12, day: 11, hour: 23, minute: 59),
                      record(month: 12, day: 12, hour: 0),
                      record(month: 12, day: 13, hour: 23, minute: 59),
                      record(month: 12, day: 14, hour: 0),
                      record(month: 9, day: 18, hour: 23, minute: 59),
                      record(month: 12, day: 18, hour: 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.sides.map(\.count), [2, 3])
        XCTAssertEqual(boundary.sides.map(\.sharePercent), [40, 60])
        XCTAssertEqual(boundary.totalCount, 5)
        XCTAssertEqual(boundary.outsideWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)

        let empty = ECGClassificationWeekdayWeekendCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.sides.map(\.sharePercent), [nil, nil])
        XCTAssertNil(empty.sides[0].topSharePercent)
        XCTAssertTrue(empty.sides[0].lineText.contains("没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有工作日：缺边点名
        let weekdayOnly = ECGClassificationWeekdayWeekendCalendar.summarize(
            records: [record(month: 12, day: 17, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(weekdayOnly.sides.map(\.count), [1, 0])
        XCTAssertTrue(weekdayOnly.summaryLine.contains("周末暂无记录"))
    }

    func testMeasurementWeekdayWeekendCalendar() {
        // 工作日：12/17 周四 08:00 与 10:00（同日两条）、12/16 周三、
        //   12/15 周二、12/14 周一（5 条 4 天，占全部 56%）；
        // 周末：12/13 周日、12/12 周六两条（同日）、12/6 周日
        //   （4 条 3 天，占全部 44%）；
        // 9/18 窗口外、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 12, day: 17, hour: 8),
            record(month: 12, day: 17, hour: 10),
            record(month: 12, day: 16, hour: 9),
            record(month: 12, day: 15, hour: 11),
            record(month: 12, day: 14, hour: 12),
            record(month: 12, day: 13, hour: 17),
            record(month: 12, day: 12, hour: 9),
            record(month: 12, day: 12, hour: 18),
            record(month: 12, day: 6, hour: 8),
            record(month: 9, day: 18, hour: 8),
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25, hour: 8)
        ]
        let result = ECGMeasurementWeekdayWeekendCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.sides.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.sides.map(\.count), [5, 4])
        XCTAssertEqual(result.sides.map(\.measuredDays), [4, 3])
        XCTAssertEqual(result.sides.map(\.sharePercent), [56, 44])
        XCTAssertEqual(result.totalCount, 9)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.sides[0].lineText
            .contains("工作日（周一至周五）：5 条（4 天） · 占全部 56% · 该边 64 天里有测 4 天"))
        XCTAssertTrue(result.sides[1].lineText
            .contains("周末（周六、周日）：4 条（3 天） · 占全部 44% · 该边 26 天里有测 3 天"))
        XCTAssertTrue(result.summaryLine
            .contains("近 90 个完整日共 9 条（工作日 64 天、周末 26 天）"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
    }

    func testMeasurementWeekdayWeekendBoundaryEmptyAndTodayOnly() {
        // 9/19 周六窗口首日、12/12 周六 00:00、12/13 周日 23:59 为周末；
        // 12/11 周五 23:59、12/14 周一 00:00 为工作日；
        // 9/18 窗口外、12/18 今天
        let boundary = ECGMeasurementWeekdayWeekendCalendar.summarize(
            records: [record(month: 9, day: 19, hour: 6),
                      record(month: 12, day: 11, hour: 23, minute: 59),
                      record(month: 12, day: 12, hour: 0),
                      record(month: 12, day: 13, hour: 23, minute: 59),
                      record(month: 12, day: 14, hour: 0),
                      record(month: 9, day: 18, hour: 23, minute: 59),
                      record(month: 12, day: 18, hour: 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.sides.map(\.count), [2, 3])
        XCTAssertEqual(boundary.sides.map(\.measuredDays), [2, 3])
        XCTAssertEqual(boundary.outsideWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)

        let empty = ECGMeasurementWeekdayWeekendCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.sides.map(\.sharePercent), [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有今天的记录：完整日窗口内为空，如实说明未计入
        let todayOnly = ECGMeasurementWeekdayWeekendCalendar.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(todayOnly.totalCount, 0)
        XCTAssertEqual(todayOnly.todayExcluded, 1)
        XCTAssertTrue(todayOnly.summaryLine
            .contains("近 90 个完整日没有心电记录"))
        XCTAssertTrue(todayOnly.summaryLine
            .contains("今天的 1 条还没过完完整日，未计入工作日周末"))
    }
}
