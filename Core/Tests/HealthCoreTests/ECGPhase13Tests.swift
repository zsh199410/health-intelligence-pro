import XCTest
@testable import HealthCore

final class ECGPhase13Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；近 90 个完整日为
    /// 9 月 19 日至 12 月 17 日，今天不进窗口；窗口内周一至周日
    /// 天数 [13, 13, 13, 13, 12, 13, 13]，`date` 已核 9/19 周六、
    /// 12/11 周五、12/12 周六、12/13 周日、12/14 周一、12/15 周二、
    /// 12/16 周三、12/17 周四）。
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

    func testClassificationWeekdayCalendar() {
        // 周一 12/14 两条窦性（占全部 20%，最多窦性约占该天 100%）；
        // 周二 12/15 房颤、周三 12/16 窦性、周四 12/17 窦性（各 10%）；
        // 周五 12/11 房颤 + 窦性（2 条 2 类，并列按名称升序最多房颤，
        //   约占该天 50%，占全部 20%）；
        // 周六 12/12 房颤（10%）；周日 12/13 房颤 + 12/6 窦性
        //   （2 条 2 类，最多房颤约占该天 50%，占全部 20%）；
        // 9/18 窗口外、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 12, day: 14, hour: 8),
            record(month: 12, day: 14, hour: 20),
            record(month: 12, day: 15, hour: 10, classification: "房颤"),
            record(month: 12, day: 16, hour: 9),
            record(month: 12, day: 17, hour: 8),
            record(month: 12, day: 11, hour: 9, classification: "房颤"),
            record(month: 12, day: 11, hour: 21),
            record(month: 12, day: 12, hour: 18, classification: "房颤"),
            record(month: 12, day: 13, hour: 17, classification: "房颤"),
            record(month: 12, day: 6, hour: 8),
            record(month: 9, day: 18, hour: 8),
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25, hour: 8)
        ]
        let result = ECGClassificationWeekdayCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.days.map(\.label),
                       ["周一", "周二", "周三", "周四", "周五", "周六", "周日"])
        XCTAssertEqual(result.days.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.count), [2, 1, 1, 1, 2, 1, 2])
        XCTAssertEqual(result.days.map(\.classificationCount),
                       [1, 1, 1, 1, 2, 1, 2])
        XCTAssertEqual(result.days.map(\.topClassification),
                       ["窦性心律", "房颤", "窦性心律", "窦性心律",
                        "房颤", "房颤", "房颤"])
        XCTAssertEqual(result.days.map(\.sharePercent),
                       [20, 10, 10, 10, 20, 10, 20])
        XCTAssertEqual(result.days.map(\.topSharePercent),
                       [100, 100, 100, 100, 50, 100, 50])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.days[0].lineText
            .contains("周一：2 条 · 占全部 20% · 1 类 · 最多的是窦性心律 2 条，约占该天 100%"))
        XCTAssertTrue(result.days[4].lineText
            .contains("周五：2 条 · 占全部 20% · 2 类 · 最多的是房颤 1 条，约占该天 50%"))
        XCTAssertTrue(result.summaryLine.contains("近 90 个完整日共 10 条"))
        XCTAssertTrue(result.summaryLine.contains("法定节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains("条数不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
    }

    func testClassificationWeekdayBoundaryEmptyAndMissing() {
        // 星期与窗口边界：9/19 周六窗口首日、12/11 周五 23:59、
        // 12/12 周六 00:00、12/13 周日 23:59、12/14 周一 00:00；
        // 9/18 23:59 窗口外、12/18 00:00 今天
        let boundary = ECGClassificationWeekdayCalendar.summarize(
            records: [record(month: 9, day: 19, hour: 6),
                      record(month: 12, day: 11, hour: 23, minute: 59),
                      record(month: 12, day: 12, hour: 0),
                      record(month: 12, day: 13, hour: 23, minute: 59),
                      record(month: 12, day: 14, hour: 0),
                      record(month: 9, day: 18, hour: 23, minute: 59),
                      record(month: 12, day: 18, hour: 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.days.map(\.count), [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(boundary.days.map(\.sharePercent),
                       [20, 0, 0, 0, 20, 40, 20])
        XCTAssertEqual(boundary.totalCount, 5)
        XCTAssertEqual(boundary.outsideWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)
        XCTAssertTrue(boundary.summaryLine
            .contains("周二、周三、周四暂无记录"))
        XCTAssertTrue(boundary.days[1].lineText.contains("周二：没有记录"))

        let empty = ECGClassificationWeekdayCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.days.map(\.sharePercent),
                       [nil, nil, nil, nil, nil, nil, nil])
        XCTAssertNil(empty.days[0].topSharePercent)
        XCTAssertTrue(empty.days[0].lineText.contains("没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有周一：缺天逐天点名
        let mondayOnly = ECGClassificationWeekdayCalendar.summarize(
            records: [record(month: 12, day: 14, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(mondayOnly.days.map(\.count), [1, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(mondayOnly.summaryLine
            .contains("周二、周三、周四、周五、周六、周日暂无记录"))
    }

    func testMeasurementWeekdayCalendar() {
        // 周一 12/14、周二 12/15、周四 12/17、周五 12/11 各 1 条 1 天；
        // 周三 12/16 两条同日（2 条 1 天）；周六 12/12 两条同日；
        // 周日 12/13 + 12/6（2 条 2 天）；占全部 [10,10,20,10,10,20,20]%；
        // 9/18 窗口外、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 12, day: 14, hour: 12),
            record(month: 12, day: 15, hour: 11),
            record(month: 12, day: 16, hour: 9),
            record(month: 12, day: 16, hour: 21),
            record(month: 12, day: 17, hour: 8),
            record(month: 12, day: 11, hour: 9),
            record(month: 12, day: 12, hour: 9),
            record(month: 12, day: 12, hour: 18),
            record(month: 12, day: 13, hour: 17),
            record(month: 12, day: 6, hour: 8),
            record(month: 9, day: 18, hour: 8),
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25, hour: 8)
        ]
        let result = ECGMeasurementWeekdayCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.days.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.count), [1, 1, 2, 1, 1, 2, 2])
        XCTAssertEqual(result.days.map(\.measuredDays),
                       [1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.days.map(\.sharePercent),
                       [10, 10, 20, 10, 10, 20, 20])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.days[2].lineText
            .contains("周三：2 条（1 天） · 占全部 20% · 窗口内 13 个周三里有测 1 天"))
        XCTAssertTrue(result.days[6].lineText
            .contains("周日：2 条（2 天） · 占全部 20% · 窗口内 13 个周日里有测 2 天"))
        XCTAssertTrue(result.summaryLine.contains("近 90 个完整日共 10 条"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
    }

    func testMeasurementWeekdayBoundaryEmptyAndTodayOnly() {
        // 9/19 周六窗口首日、12/11 周五 23:59、12/12 周六 00:00、
        // 12/13 周日 23:59、12/14 周一 00:00；9/18 窗口外、12/18 今天
        let boundary = ECGMeasurementWeekdayCalendar.summarize(
            records: [record(month: 9, day: 19, hour: 6),
                      record(month: 12, day: 11, hour: 23, minute: 59),
                      record(month: 12, day: 12, hour: 0),
                      record(month: 12, day: 13, hour: 23, minute: 59),
                      record(month: 12, day: 14, hour: 0),
                      record(month: 9, day: 18, hour: 23, minute: 59),
                      record(month: 12, day: 18, hour: 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.days.map(\.count), [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(boundary.days.map(\.measuredDays),
                       [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(boundary.outsideWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)

        let empty = ECGMeasurementWeekdayCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.days.map(\.sharePercent),
                       [nil, nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有今天的记录：完整日窗口内为空，如实说明未计入
        let todayOnly = ECGMeasurementWeekdayCalendar.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(todayOnly.totalCount, 0)
        XCTAssertEqual(todayOnly.todayExcluded, 1)
        XCTAssertTrue(todayOnly.summaryLine
            .contains("近 90 个完整日没有心电记录"))
        XCTAssertTrue(todayOnly.summaryLine
            .contains("今天的 1 条还没过完完整日，未计入星期几"))
    }
}
