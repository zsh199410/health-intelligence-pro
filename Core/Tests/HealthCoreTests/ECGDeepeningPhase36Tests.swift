import XCTest
@testable import HealthCore

final class ECGDeepeningPhase36Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；近147个完整日为
    /// 7 月 24 日至 12 月 17 日，此前147个完整日为 2 月 27 日至
    /// 7 月 23 日，今天不进窗口，Python 已核）。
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

    func testClassificationRolling147() {
        // 此前147天逐条核：7/3、7/17、7/20、7/21 窦性 + 7/10、7/23 房颤
        //   （6 条 2 类，最多窦性 4 条约占该段 67%）；
        // 近147天逐条核：10/2、10/23、11/6、11/20、12/17 窦性
        //   + 10/30、11/13、12/4 房颤
        //   （8 条 2 类，最多窦性 5 条约占该段 63%，62.5 四舍五入）；
        // 最多占比相差用未四舍五入值 (5/8-4/6)*100≈-4.2 个百分点；
        // 2/26 窗口之前、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 7, day: 3, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 17, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 10, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 7, day: 20, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 23, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 7, day: 21, hour: 8, minute: 0,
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
            record(month: 2, day: 26, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 25, hour: 8, minute: 0,
                   classification: "窦性心律")
        ]
        let result = ECGClassificationRolling147.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label), ["近147天", "此前147天"])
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
            "近147天：8 条 · 2 类 · 最多的是窦性心律 5 条，约占该段 63%"))
        XCTAssertTrue(result.segments[0].lineText.contains(
            "窦性心律 5 条（63%）、房颤 3 条（38%）"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前147天：6 条 · 2 类 · 最多的是窦性心律 4 条，约占该段 67%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近294个完整日共 14 条（近147天 8 条、此前147天 6 条）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近147天最多的一类占该段比例比此前147天低 4.2 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 147 天约二十一周，比 140 天窗稍稳、比 30 天窗记录更多但更不贴近最近"))
        XCTAssertTrue(result.summaryLine.contains(
            "占比仍可能被连续十八十九周的测量左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "记录少的一段占比易被单次测量左右"))
        XCTAssertTrue(result.summaryLine.contains("不按自然周切分"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.summaryLine.contains(
            "此前147天最前面 204 天可能读不到，此前段可能低估"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
    }

    func testClassificationBoundaryEmptyAndRecentOnly() {
        // 段边界逐条核：2/26 23:59 窗口之前、2/27 00:00 此前段首日、
        // 7/23 23:59 此前段末日、7/24 00:00 近段首日、
        // 12/17 23:59 近段末日、12/18 00:00 今天；
        // 两段各 2 条全窦性，最多占比同为 100%，相差 0.0
        let boundary = ECGClassificationRolling147.summarize(
            records: [record(month: 2, day: 26, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 2, day: 27, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 7, day: 23, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 7, day: 24, hour: 0, minute: 0,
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

        let empty = ECGClassificationRolling147.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.topSharePercent), [nil, nil])
        XCTAssertNil(empty.segments[0].topShareFraction)
        XCTAssertTrue(empty.segments[0].lineText.contains("近147天：没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertFalse(empty.summaryLine.contains("相差"))

        // 只有近147天：此前段点名不能对照，不填零、不报相差
        let recentOnly = ECGClassificationRolling147.summarize(
            records: [record(month: 12, day: 14, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.count), [1, 0])
        XCTAssertTrue(recentOnly.summaryLine
            .contains("此前147天没有记录，两段不能对照"))
        XCTAssertFalse(recentOnly.summaryLine.contains("相差"))
    }

    func testMeasurementRolling147() {
        // 此前147天逐条核：7/3 两条同日 + 7/10、7/17、7/20、7/21、7/23
        //   （7 条 6 天，有测占 6/147≈4%）；
        // 近147天逐条核：10/2、10/16、10/23、10/30、11/6、11/13、11/20、12/4
        //   + 12/17 两条同日（10 条 9 天，有测占 9/147≈6%）；
        // 相差用未四舍五入值 (9/147-6/147)*100≈2.0 个百分点；
        // 2/26 窗口之前、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 7, day: 3, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 3, hour: 20, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 10, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 17, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 20, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 21, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 7, day: 23, hour: 8, minute: 0,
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
            record(month: 2, day: 26, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 25, hour: 8, minute: 0,
                   classification: "窦性心律")
        ]
        let result = ECGMeasurementRolling147.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label), ["近147天", "此前147天"])
        XCTAssertEqual(result.segments.map(\.count), [10, 7])
        XCTAssertEqual(result.segments.map(\.measuredDays), [9, 6])
        XCTAssertEqual(result.segments.map(\.measuredSharePercent), [6, 4])
        XCTAssertEqual(result.totalCount, 17)
        XCTAssertEqual(result.beforeWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近147天：10 条（9 天） · 147 天里有测 9 天，约占 6%"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前147天：7 条（6 天） · 147 天里有测 6 天，约占 4%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近294个完整日共 17 条（近147天 10 条、此前147天 7 条）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近147天有测天数占该段天数比例比此前147天高 2.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "占比仍可能被连续十八十九周的测量左右"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
        XCTAssertTrue(result.summaryLine.contains(
            "此前147天最前面 204 天可能读不到，此前段可能低估"))
    }

    func testMeasurementBoundaryEmptyAndTodayOnly() {
        // 2/27 00:00 此前段首日、7/23 23:59 此前段末日、
        // 7/24 00:00 近段首日、12/17 23:59 近段末日；
        // 2/26 23:59 窗口之前、12/18 00:00 今天；
        // 两段各 2 条 2 天，有测占比同为 2/147≈1%，相差 0.0
        let boundary = ECGMeasurementRolling147.summarize(
            records: [record(month: 2, day: 26, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 2, day: 27, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 7, day: 23, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 7, day: 24, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 12, day: 17, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 12, day: 18, hour: 0, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.segments.map(\.count), [2, 2])
        XCTAssertEqual(boundary.segments.map(\.measuredDays), [2, 2])
        XCTAssertEqual(boundary.segments.map(\.measuredSharePercent),
                       [1, 1])
        XCTAssertEqual(boundary.beforeWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)
        XCTAssertTrue(boundary.summaryLine.contains(
            "两段有测天数占该段天数比例相同，相差 0.0 个百分点"))

        let empty = ECGMeasurementRolling147.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.measuredSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertFalse(empty.summaryLine.contains("相差"))

        // 只有今天的记录：完整日窗口内为空，如实说明未计入
        let todayOnly = ECGMeasurementRolling147.summarize(
            records: [record(month: 12, day: 18, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(todayOnly.totalCount, 0)
        XCTAssertEqual(todayOnly.todayExcluded, 1)
        XCTAssertTrue(todayOnly.summaryLine
            .contains("近294个完整日没有心电记录"))
        XCTAssertTrue(todayOnly.summaryLine
            .contains("今天的 1 条还没过完完整日，未计入对照"))

        // 只有此前147天：近段点名不能对照，不填零、不报相差
        let priorOnly = ECGMeasurementRolling147.summarize(
            records: [record(month: 7, day: 23, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(priorOnly.segments.map(\.count), [0, 1])
        XCTAssertTrue(priorOnly.summaryLine
            .contains("近147天没有记录，两段不能对照"))
        XCTAssertFalse(priorOnly.summaryLine.contains("相差"))
    }
}
