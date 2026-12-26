import XCTest
@testable import HealthCore

final class ECGPhase11Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；近 90 个完整日为
    /// 9 月 19 日至 12 月 17 日，今天不进窗口）。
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

    func testClassificationDaypartCalendar() {
        // 晨：12/17 08:00、12/16 09:00 窦性 + 12/15 11:59 房颤
        //   （3 条 2 类，最多窦性 2 条约占该时段 67%，占全部 30%）；
        // 午：12/14 12:00、12/13 17:00 窦性（2 条 1 类，占全部 20%）；
        // 晚：12/12 18:00、12/11 20:00 房颤 + 12/10 23:59 窦性
        //   （3 条 2 类，最多房颤 2 条约占该时段 67%，占全部 30%）；
        // 夜：12/9 00:30、12/8 05:59 窦性（2 条，占全部 20%）；
        // 9/18 窗口外、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 12, day: 17, hour: 8),
            record(month: 12, day: 16, hour: 9),
            record(month: 12, day: 15, hour: 11, minute: 59,
                   classification: "房颤"),
            record(month: 12, day: 14, hour: 12),
            record(month: 12, day: 13, hour: 17),
            record(month: 12, day: 12, hour: 18, classification: "房颤"),
            record(month: 12, day: 11, hour: 20, classification: "房颤"),
            record(month: 12, day: 10, hour: 23, minute: 59),
            record(month: 12, day: 9, hour: 0, minute: 30),
            record(month: 12, day: 8, hour: 5, minute: 59),
            record(month: 9, day: 18, hour: 8),
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25, hour: 8)
        ]
        let result = ECGClassificationDaypartCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label),
                       ["晨间", "午间", "晚间", "夜间"])
        XCTAssertEqual(result.segments.map(\.count), [3, 2, 3, 2])
        XCTAssertEqual(result.segments.map(\.classificationCount),
                       [2, 1, 2, 1])
        XCTAssertEqual(result.segments.map(\.topClassification),
                       ["窦性心律", "窦性心律", "房颤", "窦性心律"])
        XCTAssertEqual(result.segments.map(\.sharePercent), [30, 20, 30, 20])
        XCTAssertEqual(result.segments.map(\.topSharePercent),
                       [67, 100, 67, 100])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText
            .contains("晨间（6–12时）：3 条 · 占全部 30% · 2 类 · 最多的是窦性心律 2 条，约占该时段 67%"))
        XCTAssertTrue(result.segments[3].lineText
            .contains("夜间（0–6时）：2 条"))
        // 晨、晚并列 3 条，最集中取靠前的晨间
        XCTAssertTrue(result.summaryLine.contains("近 90 个完整日共 10 条"))
        XCTAssertTrue(result.summaryLine
            .contains("记录最集中在晨间（3 条，占 30%）"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
    }

    func testClassificationDaypartBoundaryEmptyAndMissing() {
        // 段边界与窗口边界：9/19 06:00 窗口首日晨段、12/17 12:00 午段、
        // 12/17 18:00 晚段、12/17 00:00 夜段；9/18 23:59 窗口外、
        // 12/18 00:00 今天未过完完整日
        let boundary = ECGClassificationDaypartCalendar.summarize(
            records: [record(month: 9, day: 19, hour: 6),
                      record(month: 12, day: 17, hour: 12),
                      record(month: 12, day: 17, hour: 18),
                      record(month: 12, day: 17, hour: 0),
                      record(month: 9, day: 18, hour: 23, minute: 59),
                      record(month: 12, day: 18, hour: 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.segments.map(\.count), [1, 1, 1, 1])
        XCTAssertEqual(boundary.totalCount, 4)
        XCTAssertEqual(boundary.outsideWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)

        let empty = ECGClassificationDaypartCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.sharePercent),
                       [nil, nil, nil, nil])
        XCTAssertNil(empty.segments[0].topSharePercent)
        XCTAssertTrue(empty.segments[0].lineText.contains("没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有晨段：缺段逐段点名
        let morningOnly = ECGClassificationDaypartCalendar.summarize(
            records: [record(month: 12, day: 17, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(morningOnly.segments.map(\.count), [1, 0, 0, 0])
        XCTAssertTrue(morningOnly.summaryLine
            .contains("午间、晚间、夜间暂无记录"))
    }

    func testMeasurementDaypartCalendar() {
        // 晨：12/17 周四 08:00 与 10:00（同日两条）、12/16 周三 09:00、
        //   12/15 周二 11:59（4 条 3 天，工作日 4 周末 0，占全部 36%）；
        // 午：12/14 周一 12:00、12/13 周日 17:00
        //   （2 条 2 天，工作日 1 周末 1，占全部 18%）；
        // 晚：12/12 周六 18:00、12/11 周五 20:00、12/10 周四 23:59
        //   （3 条 3 天，工作日 2 周末 1，占全部 27%）；
        // 夜：12/9 周三 00:30、12/8 周二 05:59
        //   （2 条 2 天，工作日 2 周末 0，占全部 18%）；
        // 9/18 窗口外、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 12, day: 17, hour: 8),
            record(month: 12, day: 17, hour: 10),
            record(month: 12, day: 16, hour: 9),
            record(month: 12, day: 15, hour: 11, minute: 59),
            record(month: 12, day: 14, hour: 12),
            record(month: 12, day: 13, hour: 17),
            record(month: 12, day: 12, hour: 18),
            record(month: 12, day: 11, hour: 20),
            record(month: 12, day: 10, hour: 23, minute: 59),
            record(month: 12, day: 9, hour: 0, minute: 30),
            record(month: 12, day: 8, hour: 5, minute: 59),
            record(month: 9, day: 18, hour: 8),
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25, hour: 8)
        ]
        let result = ECGMeasurementDaypartCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [4, 2, 3, 2])
        XCTAssertEqual(result.segments.map(\.measuredDays), [3, 2, 3, 2])
        XCTAssertEqual(result.segments.map(\.weekdayCount), [4, 1, 2, 2])
        XCTAssertEqual(result.segments.map(\.weekendCount), [0, 1, 1, 0])
        XCTAssertEqual(result.segments.map(\.sharePercent), [36, 18, 27, 18])
        XCTAssertEqual(result.totalCount, 11)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText
            .contains("晨间（6–12时）：4 条（3 天） · 占全部 36% · 工作日 4 条 · 周末 0 条"))
        XCTAssertTrue(result.summaryLine
            .contains("测量最集中在晨间（4 条，占 36%）"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
    }

    func testMeasurementDaypartBoundaryEmptyAndTodayOnly() {
        // 9/19 周六 06:00 晨段（周末）、12/17 周四 12:00 午段、
        // 18:00 晚段、00:00 夜段（均工作日）；9/18 窗口外、12/18 今天
        let boundary = ECGMeasurementDaypartCalendar.summarize(
            records: [record(month: 9, day: 19, hour: 6),
                      record(month: 12, day: 17, hour: 12),
                      record(month: 12, day: 17, hour: 18),
                      record(month: 12, day: 17, hour: 0),
                      record(month: 9, day: 18, hour: 23, minute: 59),
                      record(month: 12, day: 18, hour: 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.segments.map(\.count), [1, 1, 1, 1])
        XCTAssertEqual(boundary.segments.map(\.measuredDays), [1, 1, 1, 1])
        XCTAssertEqual(boundary.segments.map(\.weekdayCount), [0, 1, 1, 1])
        XCTAssertEqual(boundary.segments.map(\.weekendCount), [1, 0, 0, 0])
        XCTAssertEqual(boundary.outsideWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)

        let empty = ECGMeasurementDaypartCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.sharePercent),
                       [nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        // 只有今天的记录：完整日窗口内为空，如实说明未计入
        let todayOnly = ECGMeasurementDaypartCalendar.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(todayOnly.totalCount, 0)
        XCTAssertEqual(todayOnly.todayExcluded, 1)
        XCTAssertTrue(todayOnly.summaryLine
            .contains("近 90 个完整日没有心电记录"))
        XCTAssertTrue(todayOnly.summaryLine
            .contains("今天的 1 条还没过完完整日，未计入时段"))
    }
}
