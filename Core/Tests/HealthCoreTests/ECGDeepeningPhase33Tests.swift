import XCTest
@testable import HealthCore

final class ECGDeepeningPhase33Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；近126个完整日为
    /// 8 月 14 日至 12 月 17 日，此前126个完整日为 4 月 10 日至
    /// 8 月 13 日，今天不进窗口，Python 已核）。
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

    func testClassificationRolling126() {
        // 此前126天逐条核：7/10、7/31、8/7、8/12 窦性 + 8/10、8/13 房颤
        //   （6 条 2 类，最多窦性 4 条约占该段 67%）；
        // 近126天逐条核：10/2、10/23、11/6、11/20、12/17 窦性
        //   + 10/30、11/13、12/4 房颤
        //   （8 条 2 类，最多窦性 5 条约占该段 63%，62.5 四舍五入）；
        // 最多占比相差用未四舍五入值 (5/8-4/6)*100≈-4.2 个百分点；
        // 4/9 窗口之前、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 7, day: 10, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 31, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 8, day: 10, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 8, day: 7, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 8, day: 13, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 8, day: 12, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 2, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 23, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 30, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 11, day: 6, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 13, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 11, day: 20, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 4, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 12, day: 17, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 4, day: 9, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 25, hour: 8, minute: 0,
                   classification: "窦性心律")
        ]
        let result = ECGClassificationRolling126.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label), ["近126天", "此前126天"])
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
            "近126天：8 条 · 2 类 · 最多的是窦性心律 5 条，约占该段 63%"))
        XCTAssertTrue(result.segments[0].lineText.contains(
            "窦性心律 5 条（63%）、房颤 3 条（38%）"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前126天：6 条 · 2 类 · 最多的是窦性心律 4 条，约占该段 67%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近252个完整日共 14 条（近126天 8 条、此前126天 6 条）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近126天最多的一类占该段比例比此前126天低 4.2 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 126 天约十八周，比 119 天窗稍稳、比 30 天窗记录更多但更不贴近最近"))
        XCTAssertTrue(result.summaryLine.contains(
            "占比仍可能被连续十五十六周的测量左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "记录少的一段占比易被单次测量左右"))
        XCTAssertTrue(result.summaryLine.contains("不按自然周切分"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.summaryLine.contains(
            "此前126天最前面 162 天可能读不到，此前段可能低估"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
    }

    func testClassificationBoundaryEmptyAndRecentOnly() {
        // 段边界逐条核：4/9 23:59 窗口之前、4/10 00:00 此前段首日、
        // 8/13 23:59 此前段末日、8/14 00:00 近段首日、
        // 12/17 23:59 近段末日、12/18 00:00 今天；
        // 两段各 2 条全窦性，最多占比同为 100%，相差 0.0
        let boundary = ECGClassificationRolling126.summarize(
            records: [record(month: 4, day: 9, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 4, day: 10, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 8, day: 13, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 8, day: 14, hour: 0, minute: 0,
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

        let empty = ECGClassificationRolling126.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.topSharePercent), [nil, nil])
        XCTAssertNil(empty.segments[0].topShareFraction)
        XCTAssertTrue(empty.segments[0].lineText.contains("近126天：没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertFalse(empty.summaryLine.contains("相差"))

        // 只有近126天：此前段点名不能对照，不填零、不报相差
        let recentOnly = ECGClassificationRolling126.summarize(
            records: [record(month: 12, day: 14, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.count), [1, 0])
        XCTAssertTrue(recentOnly.summaryLine
            .contains("此前126天没有记录，两段不能对照"))
        XCTAssertFalse(recentOnly.summaryLine.contains("相差"))
    }

    func testMeasurementRolling126() {
        // 此前126天逐条核：7/10 两条同日 + 7/24、8/7、8/10、8/12、8/13
        //   （7 条 6 天，有测占 6/126≈5%）；
        // 近126天逐条核：10/2、10/16、10/23、10/30、11/6、11/13、11/20、12/4
        //   + 12/17 两条同日（10 条 9 天，有测占 9/126≈8%）；
        // 相差用未四舍五入值 (9/126-6/126)*100≈2.5 个百分点；
        // 4/9 窗口之前、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 7, day: 10, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 10, hour: 20, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 24, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 8, day: 7, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 8, day: 10, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 8, day: 12, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 8, day: 13, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 2, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 16, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 23, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 30, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 6, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 13, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 20, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 4, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 17, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 17, hour: 20, minute: 0,
                   classification: "窦性心律"),
            record(month: 4, day: 9, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 25, hour: 8, minute: 0,
                   classification: "窦性心律")
        ]
        let result = ECGMeasurementRolling126.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label), ["近126天", "此前126天"])
        XCTAssertEqual(result.segments.map(\.count), [10, 7])
        XCTAssertEqual(result.segments.map(\.measuredDays), [9, 6])
        XCTAssertEqual(result.segments.map(\.measuredSharePercent), [7, 5])
        XCTAssertEqual(result.totalCount, 17)
        XCTAssertEqual(result.beforeWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近126天：10 条（9 天） · 126 天里有测 9 天，约占 7%"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前126天：7 条（6 天） · 126 天里有测 6 天，约占 5%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近252个完整日共 17 条（近126天 10 条、此前126天 7 条）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近126天有测天数占该段天数比例比此前126天高 2.4 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "占比仍可能被连续十五十六周的测量左右"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
        XCTAssertTrue(result.summaryLine.contains(
            "此前126天最前面 162 天可能读不到，此前段可能低估"))
    }

    func testMeasurementBoundaryEmptyAndTodayOnly() {
        // 4/10 00:00 此前段首日、8/13 23:59 此前段末日、
        // 8/14 00:00 近段首日、12/17 23:59 近段末日；
        // 4/9 23:59 窗口之前、12/18 00:00 今天；
        // 两段各 2 条 2 天，有测占比同为 2/126≈2%，相差 0.0
        let boundary = ECGMeasurementRolling126.summarize(
            records: [record(month: 4, day: 9, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 4, day: 10, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 8, day: 13, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 8, day: 14, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 12, day: 17, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 12, day: 18, hour: 0, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.segments.map(\.count), [2, 2])
        XCTAssertEqual(boundary.segments.map(\.measuredDays), [2, 2])
        XCTAssertEqual(boundary.segments.map(\.measuredSharePercent),
                       [2, 2])
        XCTAssertEqual(boundary.beforeWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)
        XCTAssertTrue(boundary.summaryLine.contains(
            "两段有测天数占该段天数比例相同，相差 0.0 个百分点"))

        let empty = ECGMeasurementRolling126.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.measuredSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertFalse(empty.summaryLine.contains("相差"))

        // 只有今天的记录：完整日窗口内为空，如实说明未计入
        let todayOnly = ECGMeasurementRolling126.summarize(
            records: [record(month: 12, day: 18, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(todayOnly.totalCount, 0)
        XCTAssertEqual(todayOnly.todayExcluded, 1)
        XCTAssertTrue(todayOnly.summaryLine
            .contains("近252个完整日没有心电记录"))
        XCTAssertTrue(todayOnly.summaryLine
            .contains("今天的 1 条还没过完完整日，未计入对照"))

        // 只有此前126天：近段点名不能对照，不填零、不报相差
        let priorOnly = ECGMeasurementRolling126.summarize(
            records: [record(month: 8, day: 13, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(priorOnly.segments.map(\.count), [0, 1])
        XCTAssertTrue(priorOnly.summaryLine
            .contains("近126天没有记录，两段不能对照"))
        XCTAssertFalse(priorOnly.summaryLine.contains("相差"))
    }
}
