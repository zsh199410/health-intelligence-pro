import XCTest
@testable import HealthCore

final class ECGPhase14Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五；近 90 个完整日为
    /// 9 月 19 日至 12 月 17 日，今天不进窗口；窗口内一月至十二月
    /// 天数 [0,0,0,0,0,0,0,0,12,31,30,17]，一月至八月在读窗之外，
    /// `date` 已核 9/19、9/30、10/1、10/31、11/1、11/30、12/1、
    /// 12/17、12/18 的日期与星期）。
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

    func testClassificationMonthCalendar() {
        // 九月 9/19 窦性 + 9/20 房颤（2 条 2 类，并列按名称升序
        //   最多房颤约占该月 50%，占全部 20%）；
        // 十月 10/1、10/2 窦性 + 10/3 房颤（3 条，最多窦性约占 67%，30%）；
        // 十一月 11/1、11/2 窦性（2 条，最多窦性约占 100%，20%）；
        // 十二月 12/1、12/2 房颤 + 12/3 窦性（3 条，最多房颤约占 67%，30%）；
        // 最多的一类占该月比例最高十一月 100%、最低九月 50%，相差 50.0
        // 个百分点；9/18 窗口外、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 9, day: 19, hour: 8),
            record(month: 9, day: 20, hour: 8, classification: "房颤"),
            record(month: 10, day: 1, hour: 8),
            record(month: 10, day: 2, hour: 8),
            record(month: 10, day: 3, hour: 8, classification: "房颤"),
            record(month: 11, day: 1, hour: 8),
            record(month: 11, day: 2, hour: 8),
            record(month: 12, day: 1, hour: 8, classification: "房颤"),
            record(month: 12, day: 2, hour: 8, classification: "房颤"),
            record(month: 12, day: 3, hour: 8),
            record(month: 9, day: 18, hour: 8),
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25, hour: 8)
        ]
        let result = ECGClassificationMonthCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.label),
                       ["一月", "二月", "三月", "四月", "五月", "六月",
                        "七月", "八月", "九月", "十月", "十一月", "十二月"])
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [0, 0, 0, 0, 0, 0, 0, 0, 12, 31, 30, 17])
        XCTAssertEqual(result.months.map(\.count),
                       [0, 0, 0, 0, 0, 0, 0, 0, 2, 3, 2, 3])
        XCTAssertEqual(result.months.map(\.classificationCount),
                       [0, 0, 0, 0, 0, 0, 0, 0, 2, 2, 1, 2])
        XCTAssertEqual(result.months.map(\.topClassification),
                       [nil, nil, nil, nil, nil, nil, nil, nil,
                        "房颤", "窦性心律", "窦性心律", "房颤"])
        XCTAssertEqual(result.months.map(\.sharePercent),
                       [0, 0, 0, 0, 0, 0, 0, 0, 20, 30, 20, 30])
        XCTAssertEqual(result.months.map(\.topSharePercent),
                       [nil, nil, nil, nil, nil, nil, nil, nil,
                        50, 67, 100, 67])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months[0].lineText
            .contains("一月：不在近 90 个完整日窗口内"))
        XCTAssertTrue(result.months[8].lineText
            .contains("九月：2 条 · 占全部 20% · 2 类 · 最多的是房颤 1 条，约占该月 50%"))
        XCTAssertTrue(result.months[11].lineText
            .contains("十二月：3 条 · 占全部 30% · 2 类 · 最多的是房颤 2 条，约占该月 67%"))
        XCTAssertTrue(result.summaryLine.contains("近 90 个完整日共 10 条"))
        XCTAssertTrue(result.summaryLine.contains(
            "最多的一类占该月比例最高的是十一月，最低的是九月，相差 50.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "一月、二月、三月、四月、五月、六月、七月、八月不在近 90 个完整日窗口内"))
        XCTAssertTrue(result.summaryLine.contains("条数和占比不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
    }

    func testClassificationMonthBoundaryEmptyMissingAndTie() {
        // 月份与窗口边界逐条核：9/19 00:00 窗口首日归九月、
        // 9/30 23:59 归九月、10/1 00:00 归十月、11/30 23:59 归十一月、
        // 12/1 00:00 归十二月、12/17 23:59 窗口末日归十二月；
        // 9/18 23:59 窗口外、12/18 00:00 今天
        let boundary = ECGClassificationMonthCalendar.summarize(
            records: [record(month: 9, day: 19, hour: 0),
                      record(month: 9, day: 30, hour: 23, minute: 59,
                             classification: "房颤"),
                      record(month: 10, day: 1, hour: 0),
                      record(month: 11, day: 30, hour: 23, minute: 59),
                      record(month: 12, day: 1, hour: 0,
                             classification: "房颤"),
                      record(month: 12, day: 17, hour: 23, minute: 59),
                      record(month: 9, day: 18, hour: 23, minute: 59),
                      record(month: 12, day: 18, hour: 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.months.map(\.count),
                       [0, 0, 0, 0, 0, 0, 0, 0, 2, 1, 1, 2])
        XCTAssertEqual(boundary.months.map(\.sharePercent),
                       [0, 0, 0, 0, 0, 0, 0, 0, 33, 17, 17, 33])
        XCTAssertEqual(boundary.totalCount, 6)
        XCTAssertEqual(boundary.outsideWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)
        // 最多占比：九月、十二月 50% 并列最低，十月、十一月 100% 并列最高
        XCTAssertTrue(boundary.summaryLine.contains(
            "最高的是十月、十一月，最低的是九月、十二月，相差 50.0 个百分点"))

        let empty = ECGClassificationMonthCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.months.map(\.sharePercent),
                       [nil, nil, nil, nil, nil, nil,
                        nil, nil, nil, nil, nil, nil])
        XCTAssertNil(empty.months[8].topSharePercent)
        XCTAssertTrue(empty.months[8].lineText.contains("九月：没有记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertTrue(empty.summaryLine.contains("不是那些月份没有记录"))

        // 只有十二月：窗内缺月逐月点名，单月可比不足不报相差
        let decemberOnly = ECGClassificationMonthCalendar.summarize(
            records: [record(month: 12, day: 3, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(decemberOnly.months.map(\.count),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertTrue(decemberOnly.summaryLine
            .contains("九月、十月、十一月暂无记录"))
        XCTAssertFalse(decemberOnly.summaryLine.contains("相差"))

        // 并列取序先四舍五入千分位：十月最多 11/40=27.5%，
        // 十一月最多 14/51≈27.45%，千分位同为 0.275 并列最低；
        // 十二月 1 条 100% 最高，相差用未四舍五入值
        // (1-14/51)*100≈72.5 个百分点
        var tieRecords: [ECGSummary] = []
        let octoberMix = [(11, "窦性心律"), (10, "房颤"),
                          (10, "心率过高"), (9, "心率过低")]
        var octoberDay = 1
        for (amount, name) in octoberMix {
            for _ in 0..<amount {
                tieRecords.append(record(
                    month: 10, day: octoberDay, hour: 8,
                    classification: name))
                octoberDay = octoberDay % 28 + 1
            }
        }
        let novemberMix = [(14, "窦性心律"), (13, "房颤"),
                           (12, "心率过高"), (12, "心率过低")]
        var novemberDay = 1
        for (amount, name) in novemberMix {
            for _ in 0..<amount {
                tieRecords.append(record(
                    month: 11, day: novemberDay, hour: 8,
                    classification: name))
                novemberDay = novemberDay % 28 + 1
            }
        }
        tieRecords.append(record(month: 12, day: 3, hour: 8))
        let tie = ECGClassificationMonthCalendar.summarize(
            records: tieRecords, now: now, calendar: calendar)
        XCTAssertEqual(tie.months[9].count, 40)
        XCTAssertEqual(tie.months[9].topCount, 11)
        XCTAssertEqual(tie.months[10].count, 51)
        XCTAssertEqual(tie.months[10].topCount, 14)
        XCTAssertTrue(tie.summaryLine.contains(
            "最高的是十二月，最低的是十月、十一月，相差 72.5 个百分点"))
    }

    func testMeasurementMonthCalendar() {
        // 九月 9/19 两条 + 9/20（3 条 2 天，窗口内 12 天里有测 2 天）；
        // 十月 10/1、10/2、10/3（3 条 3 天，31 天里有测 3 天）；
        // 十一月 11/1（1 条 1 天，30 天里有测 1 天）；
        // 十二月 12/1、12/2、12/3（3 条 3 天，17 天里有测 3 天）；
        // 占全部 [30,30,10,30]%（九月至十二月）；
        // 有测占比最高十二月 3/17、最低十一月 1/30，
        // 相差 (3/17-1/30)*100≈14.3 个百分点；
        // 9/18 窗口外、12/18 今天、12/25 未来各 1
        let records = [
            record(month: 9, day: 19, hour: 8),
            record(month: 9, day: 19, hour: 20),
            record(month: 9, day: 20, hour: 8),
            record(month: 10, day: 1, hour: 8),
            record(month: 10, day: 2, hour: 8),
            record(month: 10, day: 3, hour: 8),
            record(month: 11, day: 1, hour: 8),
            record(month: 12, day: 1, hour: 8),
            record(month: 12, day: 2, hour: 8),
            record(month: 12, day: 3, hour: 8),
            record(month: 9, day: 18, hour: 8),
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25, hour: 8)
        ]
        let result = ECGMeasurementMonthCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [0, 0, 0, 0, 0, 0, 0, 0, 12, 31, 30, 17])
        XCTAssertEqual(result.months.map(\.count),
                       [0, 0, 0, 0, 0, 0, 0, 0, 3, 3, 1, 3])
        XCTAssertEqual(result.months.map(\.measuredDays),
                       [0, 0, 0, 0, 0, 0, 0, 0, 2, 3, 1, 3])
        XCTAssertEqual(result.months.map(\.sharePercent),
                       [0, 0, 0, 0, 0, 0, 0, 0, 30, 30, 10, 30])
        XCTAssertNil(result.months[0].measuredShareFraction)
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months[8].lineText
            .contains("九月：3 条（2 天） · 占全部 30% · 窗口内 12 天里有测 2 天"))
        XCTAssertTrue(result.months[11].lineText
            .contains("十二月：3 条（3 天） · 占全部 30% · 窗口内 17 天里有测 3 天"))
        XCTAssertTrue(result.summaryLine.contains("近 90 个完整日共 10 条"))
        XCTAssertTrue(result.summaryLine.contains(
            "有测天数占窗口内该月天数比例最高的是十二月，最低的是十一月，相差 14.3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不评价该不该测"))
    }

    func testMeasurementMonthBoundaryEmptyAndTodayOnly() {
        // 9/19 00:00 窗口首日、9/30 23:59、10/1 00:00、
        // 11/30 23:59、12/1 00:00、12/17 23:59 窗口末日；
        // 9/18 23:59 窗口外、12/18 00:00 今天
        let boundary = ECGMeasurementMonthCalendar.summarize(
            records: [record(month: 9, day: 19, hour: 0),
                      record(month: 9, day: 30, hour: 23, minute: 59),
                      record(month: 10, day: 1, hour: 0),
                      record(month: 11, day: 30, hour: 23, minute: 59),
                      record(month: 12, day: 1, hour: 0),
                      record(month: 12, day: 17, hour: 23, minute: 59),
                      record(month: 9, day: 18, hour: 23, minute: 59),
                      record(month: 12, day: 18, hour: 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(boundary.months.map(\.count),
                       [0, 0, 0, 0, 0, 0, 0, 0, 2, 1, 1, 2])
        XCTAssertEqual(boundary.months.map(\.measuredDays),
                       [0, 0, 0, 0, 0, 0, 0, 0, 2, 1, 1, 2])
        XCTAssertEqual(boundary.outsideWindowCount, 1)
        XCTAssertEqual(boundary.todayExcluded, 1)
        XCTAssertTrue(boundary.months[0].lineText
            .contains("一月：不在近 90 个完整日窗口内"))

        let empty = ECGMeasurementMonthCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.months.map(\.sharePercent),
                       [nil, nil, nil, nil, nil, nil,
                        nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
        XCTAssertFalse(empty.summaryLine.contains("相差"))

        // 只有今天的记录：完整日窗口内为空，如实说明未计入
        let todayOnly = ECGMeasurementMonthCalendar.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(todayOnly.totalCount, 0)
        XCTAssertEqual(todayOnly.todayExcluded, 1)
        XCTAssertTrue(todayOnly.summaryLine
            .contains("近 90 个完整日没有心电记录"))
        XCTAssertTrue(todayOnly.summaryLine
            .contains("今天的 1 条还没过完完整日，未计入月份"))

        // 只有十二月有测：窗内其余月份有测占比为零并列最低，
        // 十二月 1/17 最高，相差约 5.9 个百分点
        let decemberOnly = ECGMeasurementMonthCalendar.summarize(
            records: [record(month: 12, day: 3, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertTrue(decemberOnly.summaryLine
            .contains("九月、十月、十一月暂无记录"))
        XCTAssertTrue(decemberOnly.summaryLine.contains(
            "最高的是十二月，最低的是九月、十月、十一月，相差 5.9 个百分点"))
    }
}
