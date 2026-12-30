import XCTest
@testable import HealthCore

final class ECGPhase15Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；近30个完整日为
    /// 11 月 18 日至 12 月 17 日，此前30个完整日为 10 月 19 日至
    /// 11 月 17 日，今天不进窗口，`date`/Python 已核）。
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

    func testClassificationRolling30() {
        // 此前30天：10/19、11/1 窦性 + 11/17 房颤（3 条 2 类，
        //   最多窦性 2 条约占该段 67%）；
        // 近30天：11/18、12/1、12/17 窦性 + 12/5、12/10 房颤
        //   （5 条 2 类，最多窦性 3 条约占该段 60%）；
        // 最多占比相差用未四舍五入值 (3/5-2/3)*100≈-6.7 个百分点；
        // 10/18 窗口之前、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 10, day: 19, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 1, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 17, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 11, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 1, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 5, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 12, day: 10, hour: 8, minute: 0,
                   classification: "房颤"),
            record(month: 12, day: 17, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 25, hour: 8, minute: 0,
                   classification: "窦性心律")
        ]
        let result = ECGClassificationRolling30.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label), ["近30天", "此前30天"])
        XCTAssertEqual(result.segments.map(\.count), [5, 3])
        XCTAssertEqual(result.segments.map(\.classificationCount), [2, 2])
        XCTAssertEqual(result.segments.map(\.topClassification),
                       ["窦性心律", "窦性心律"])
        XCTAssertEqual(result.segments.map(\.topCount), [3, 2])
        XCTAssertEqual(result.segments.map(\.topSharePercent), [60, 67])
        XCTAssertEqual(result.segments[0].composition.map(\.classification),
                       ["窦性心律", "房颤"])
        XCTAssertEqual(result.segments[0].composition.map(\.sharePercent),
                       [60, 40])
        XCTAssertEqual(result.segments[1].composition.map(\.sharePercent),
                       [67, 33])
        XCTAssertEqual(result.totalCount, 8)
        XCTAssertEqual(result.beforeWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近30天：5 条 · 2 类 · 最多的是窦性心律 3 条，约占该段 60%"))
        XCTAssertTrue(result.segments[0].lineText.contains(
            "窦性心律 3 条（60%）、房颤 2 条（40%）"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前30天：3 条 · 2 类 · 最多的是窦性心律 2 条，约占该段 67%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近60个完整日共 8 条（近30天 5 条、此前30天 3 条）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近30天最多的一类占该段比例比此前30天低 6.7 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("记录少的一段占比易被单次测量左右"))
        XCTAssertTrue(result.summaryLine.contains("不按自然月切分"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
    }

    func testClassificationBoundaryEmptyAndRecentOnly() {
        // 段边界逐条核：10/18 23:59 窗口之前、10/19 00:00 此前段首日、
        // 11/17 23:59 此前段末日、11/18 00:00 近段首日、
        // 12/17 23:59 近段末日、12/18 00:00 今天；
        // 两段各 2 条全窦性，最多占比同为 100%，相差 0.0
        let boundary = ECGClassificationRolling30.summarize(
            records: [record(month: 10, day: 18, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 10, day: 19, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 11, day: 17, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 11, day: 18, hour: 0, minute: 0,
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
        XCTAssertFalse(boundary.summaryLine.contains("易被单次测量左右"))

        let empty = ECGClassificationRolling30.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.topSharePercent), [nil, nil])
        XCTAssertNil(empty.segments[0].topShareFraction)
        XCTAssertTrue(empty.segments[0].lineText.contains("近30天：没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertFalse(empty.summaryLine.contains("相差"))

        // 只有近30天：此前段点名不能对照，不填零、不报相差
        let recentOnly = ECGClassificationRolling30.summarize(
            records: [record(month: 12, day: 3, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.count), [1, 0])
        XCTAssertTrue(recentOnly.summaryLine
            .contains("此前30天没有记录，两段不能对照"))
        XCTAssertFalse(recentOnly.summaryLine.contains("相差"))
    }

    func testMeasurementRolling30() {
        // 此前30天：10/19 两条同日 + 11/1 + 11/17（4 条 3 天，
        //   有测占 3/30=10%）；
        // 近30天：11/18、12/1、12/5、12/10、12/17 两条同日
        //   （6 条 5 天，有测占 5/30≈17%）；
        // 相差用未四舍五入值 (5/30-3/30)*100≈6.7 个百分点；
        // 10/18 窗口之前、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 10, day: 19, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 19, hour: 20, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 1, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 17, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 11, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 1, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 5, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 10, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 17, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 17, hour: 20, minute: 0,
                   classification: "窦性心律"),
            record(month: 10, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 18, hour: 8, minute: 0,
                   classification: "窦性心律"),
            record(month: 12, day: 25, hour: 8, minute: 0,
                   classification: "窦性心律")
        ]
        let result = ECGMeasurementRolling30.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label), ["近30天", "此前30天"])
        XCTAssertEqual(result.segments.map(\.count), [6, 4])
        XCTAssertEqual(result.segments.map(\.measuredDays), [5, 3])
        XCTAssertEqual(result.segments.map(\.measuredSharePercent), [17, 10])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.beforeWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近30天：6 条（5 天） · 30 天里有测 5 天，约占 17%"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前30天：4 条（3 天） · 30 天里有测 3 天，约占 10%"))
        XCTAssertTrue(result.summaryLine.contains(
            "近60个完整日共 10 条（近30天 6 条、此前30天 4 条）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近30天有测天数占该段天数比例比此前30天高 6.7 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
    }

    func testMeasurementBoundaryEmptyAndTodayOnly() {
        // 10/19 00:00 此前段首日、11/17 23:59 此前段末日、
        // 11/18 00:00 近段首日、12/17 23:59 近段末日；
        // 10/18 23:59 窗口之前、12/18 00:00 今天；
        // 两段各 2 条 2 天，有测占比同为 2/30，相差 0.0
        let boundary = ECGMeasurementRolling30.summarize(
            records: [record(month: 10, day: 18, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 10, day: 19, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 11, day: 17, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 11, day: 18, hour: 0, minute: 0,
                             classification: "窦性心律"),
                      record(month: 12, day: 17, hour: 23, minute: 59,
                             classification: "窦性心律"),
                      record(month: 12, day: 18, hour: 0, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.segments.map(\.count), [2, 2])
        XCTAssertEqual(boundary.segments.map(\.measuredDays), [2, 2])
        XCTAssertEqual(boundary.beforeWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)
        XCTAssertTrue(boundary.summaryLine.contains(
            "两段有测天数占该段天数比例相同，相差 0.0 个百分点"))

        let empty = ECGMeasurementRolling30.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.measuredSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertFalse(empty.summaryLine.contains("相差"))

        // 只有今天的记录：完整日窗口内为空，如实说明未计入
        let todayOnly = ECGMeasurementRolling30.summarize(
            records: [record(month: 12, day: 18, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(todayOnly.totalCount, 0)
        XCTAssertEqual(todayOnly.todayExcluded, 1)
        XCTAssertTrue(todayOnly.summaryLine
            .contains("近60个完整日没有心电记录"))
        XCTAssertTrue(todayOnly.summaryLine
            .contains("今天的 1 条还没过完完整日，未计入对照"))

        // 只有此前30天：近段点名不能对照，不填零、不报相差
        let priorOnly = ECGMeasurementRolling30.summarize(
            records: [record(month: 11, day: 1, hour: 8, minute: 0,
                             classification: "窦性心律")],
            now: now, calendar: calendar)
        XCTAssertEqual(priorOnly.segments.map(\.count), [0, 1])
        XCTAssertTrue(priorOnly.summaryLine
            .contains("近30天没有记录，两段不能对照"))
        XCTAssertFalse(priorOnly.summaryLine.contains("相差"))
    }
}
