import XCTest
@testable import HealthCore

final class ECGPhase17Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；近14个完整日为
    /// 12 月 4 日至 12 月 17 日，此前14个完整日为 11 月 20 日至
    /// 12 月 3 日，今天不进窗口，Python 已核）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12, minute: 0))!
    }

    // 辅助函数无默认参数，调用逐项显式传全（145 教训）。
    private func record(month: Int, day: Int, hour: Int, minute: Int,
                        classification: String) -> ECGSummary {
        ECGSummary(id: UUID(),
                   recordedAt: calendar.date(from: DateComponents(
                       year: 2026, month: month, day: day,
                       hour: hour, minute: minute))!,
                   classification: classification,
                   averageHeartRate: 70)
    }

    func testClassificationRolling14() {
        // 此前14天：11/20、11/24、11/28、12/3 窦性 + 11/26、12/1 房颤
        //   （6 条 2 类，最多窦性 4 条约占该段 67%）；
        // 近14天：12/4、12/8、12/11、12/14、12/17 窦性
        //   + 12/6、12/10、12/16 房颤
        //   （8 条 2 类，最多窦性 5 条约占该段 63%，62.5 四舍五入）；
        // 最多占比相差用未四舍五入值 (5/8-4/6)*100≈-4.2 个百分点；
        // 11/19 窗口之前、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 11, day: 20, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 24, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 26, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 11, day: 28, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 1, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 12, day: 3, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 4, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 6, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 12, day: 8, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 10, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 12, day: 11, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 14, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 16, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 12, day: 17, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 19, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 25, hour: 8, minute: 0,
                   classification: "窦性心律")
        ]
        let result = ECGClassificationRolling14.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label), ["近14天", "此前14天"])
        XCTAssertEqual(result.segments.map(\.count), [8, 6])
        XCTAssertEqual(result.segments.map(\.classificationCount), [2, 2])
        XCTAssertEqual(result.segments.map(\.topClassification),
                       ["窦性心律", "窦性心律"])
        XCTAssertEqual(result.segments.map(\.topCount), [5, 4])
        XCTAssertEqual(result.segments.map(\.topSharePercent), [63, 67])
        XCTAssertEqual(result.segments[0].composition.map(\.classification),
                       ["窦性心律", "房颤"])
        XCTAssertEqual(result.segments[0].composition.map(\.sharePercent),
                       [63, 38])
        XCTAssertEqual(result.segments[1].composition.map(\.sharePercent),
                       [67, 33])
        XCTAssertEqual(result.totalCount, 14)
        XCTAssertEqual(result.beforeWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近14天：8 条 · 2 类 · 最多的是窦性心律 5 条，约占该段 63%"))
        XCTAssertTrue(result.segments[0].lineText.contains(
            "窦性心律 5 条（63%）、房颤 3 条（38%）"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前14天：6 条 · 2 类 · 最多的是窦性心律 4 条，约占该段 67%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近28个完整日共 14 条（近14天 8 条、此前14天 6 条）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近14天最多的一类占该段比例比此前14天低 4.2 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 14 天，比 7 天窗稍稳、比 30 天窗更贴近最近"))
        XCTAssertTrue(result.summaryLine.contains(
            "占比仍可能被连续几次测量左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "记录少的一段占比易被单次测量左右"))
        XCTAssertTrue(result.summaryLine.contains("不按自然周切分"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
    }

    func testClassificationBoundaryEmptyAndRecentOnly() {
        // 段边界逐条核：11/19 23:59 窗口之前、11/20 00:00 此前段首日、
        // 12/3 23:59 此前段末日、12/4 00:00 近段首日、
        // 12/17 23:59 近段末日、12/18 00:00 今天；
        // 两段各 2 条全窦性，最多占比同为 100%，相差 0.0
        let boundary = ECGClassificationRolling14.summarize(
            records: [record(month: 11, day: 19, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 11, day: 20, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 12, day: 3, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 12, day: 4, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 12, day: 17, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 12, day: 18, hour: 0, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.segments.map(\.count), [2, 2])
        XCTAssertEqual(boundary.segments.map(\.topSharePercent), [100, 100])
        XCTAssertEqual(boundary.beforeWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)
        XCTAssertTrue(boundary.summaryLine.contains(
            "两段最多的一类占该段比例相同，相差 0.0 个百分点"))
        XCTAssertFalse(boundary.summaryLine
            .contains("记录少的一段占比易被单次测量左右"))

        let empty = ECGClassificationRolling14.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.topSharePercent), [nil, nil])
        XCTAssertNil(empty.segments[0].topShareFraction)
        XCTAssertTrue(empty.segments[0].lineText.contains("近14天：没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertFalse(empty.summaryLine.contains("相差"))

        // 只有近14天：此前段点名不能对照，不填零、不报相差
        let recentOnly = ECGClassificationRolling14.summarize(
            records: [record(month: 12, day: 14, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.count), [1, 0])
        XCTAssertTrue(recentOnly.summaryLine
            .contains("此前14天没有记录，两段不能对照"))
        XCTAssertFalse(recentOnly.summaryLine.contains("相差"))
    }

    func testMeasurementRolling14() {
        // 此前14天：11/20 两条同日 + 11/23、11/26、11/29、12/1、12/3
        //   （7 条 6 天，有测占 6/14≈43%）；
        // 近14天：12/4、12/6、12/8、12/9、12/11、12/13、12/14、12/16
        //   + 12/17 两条同日（10 条 9 天，有测占 9/14≈64%）；
        // 相差用未四舍五入值 (9/14-6/14)*100≈21.4 个百分点；
        // 11/19 窗口之前、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 11, day: 20, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 20, hour: 20, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 23, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 26, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 29, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 1, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 3, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 4, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 6, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 8, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 9, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 11, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 13, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 14, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 16, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 17, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 17, hour: 20, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 19, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 25, hour: 8, minute: 0,
                   classification: "窦性心律")
        ]
        let result = ECGMeasurementRolling14.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label), ["近14天", "此前14天"])
        XCTAssertEqual(result.segments.map(\.count), [10, 7])
        XCTAssertEqual(result.segments.map(\.measuredDays), [9, 6])
        XCTAssertEqual(result.segments.map(\.measuredSharePercent), [64, 43])
        XCTAssertEqual(result.totalCount, 17)
        XCTAssertEqual(result.beforeWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近14天：10 条（9 天） · 14 天里有测 9 天，约占 64%"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前14天：7 条（6 天） · 14 天里有测 6 天，约占 43%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近28个完整日共 17 条（近14天 10 条、此前14天 7 条）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近14天有测天数占该段天数比例比此前14天高 21.4 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
    }

    func testMeasurementBoundaryEmptyAndTodayOnly() {
        // 11/20 00:00 此前段首日、12/3 23:59 此前段末日、
        // 12/4 00:00 近段首日、12/17 23:59 近段末日；
        // 11/19 23:59 窗口之前、12/18 00:00 今天；
        // 两段各 2 条 2 天，有测占比同为 2/14，相差 0.0
        let boundary = ECGMeasurementRolling14.summarize(
            records: [record(month: 11, day: 19, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 11, day: 20, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 12, day: 3, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 12, day: 4, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 12, day: 17, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 12, day: 18, hour: 0, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.segments.map(\.count), [2, 2])
        XCTAssertEqual(boundary.segments.map(\.measuredDays), [2, 2])
        XCTAssertEqual(boundary.segments.map(\.measuredSharePercent),
                       [14, 14])
        XCTAssertEqual(boundary.beforeWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)
        XCTAssertTrue(boundary.summaryLine.contains(
            "两段有测天数占该段天数比例相同，相差 0.0 个百分点"))

        let empty = ECGMeasurementRolling14.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.measuredSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertFalse(empty.summaryLine.contains("相差"))

        // 只有今天的记录：完整日窗口内为空，如实说明未计入
        let todayOnly = ECGMeasurementRolling14.summarize(
            records: [record(month: 12, day: 18, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(todayOnly.totalCount, 0)
        XCTAssertEqual(todayOnly.todayExcluded, 1)
        XCTAssertTrue(todayOnly.summaryLine
            .contains("近28个完整日没有心电记录"))
        XCTAssertTrue(todayOnly.summaryLine
            .contains("今天的 1 条还没过完完整日，未计入对照"))

        // 只有此前14天：近段点名不能对照，不填零、不报相差
        let priorOnly = ECGMeasurementRolling14.summarize(
            records: [record(month: 11, day: 25, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(priorOnly.segments.map(\.count), [0, 1])
        XCTAssertTrue(priorOnly.summaryLine
            .contains("近14天没有记录，两段不能对照"))
        XCTAssertFalse(priorOnly.summaryLine.contains("相差"))
    }
}
