import XCTest
@testable import HealthCore

final class ECGPhase7Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，本周自 12 月 14 日周一起，
    /// 8 个完整周自 10 月 19 日周一起）。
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

    func testClassificationAgeWeeklyCalendarRows() {
        // 窦性：今天、12/10（上周）、11/30（2 周前那一周）；
        // 房颤：12/2（16 天前）、10/25（8 周前那一周）；
        // 心率过高：10/20（59 天前）；未来 1 条排除
        let records = [
            record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 10),
            record(month: 11, day: 30),
            record(month: 12, day: 2, classification: "房颤"),
            record(month: 10, day: 25, classification: "房颤"),
            record(month: 10, day: 20, classification: "心率过高"),
            record(month: 12, day: 25)
        ]
        let result = ECGClassificationAgeWeeklyCalendar.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.totalCount, 6)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.rows.map(\.classification),
                       ["窦性心律", "房颤", "心率过高"])
        XCTAssertEqual(result.rows.map(\.totalCount), [3, 2, 1])
        XCTAssertEqual(result.rows.map(\.latestAgeDays), [0, 16, 59])
        XCTAssertEqual(result.rows.map(\.latestWeekOffset), [0, 2, 8])
        XCTAssertEqual(result.rows.map(\.currentWeekCount), [1, 0, 0])
        XCTAssertEqual(result.rows.map(\.recentFourWeekCount), [2, 1, 0])
        XCTAssertEqual(result.rows.map(\.earlierFourWeekCount), [0, 1, 1])
        XCTAssertTrue(result.rows[0].lineText.contains("最近一条是今天（就在本周）"))
        XCTAssertTrue(result.rows[1].lineText.contains("最近一条 16 天前（在 2 周前那一周）"))
        XCTAssertTrue(result.summaryLine.contains("共 6 条、3 类"))
        XCTAssertTrue(result.summaryLine.contains("近 7 天内出现过的有 1 类"))
        XCTAssertTrue(result.summaryLine.contains("超过 4 周没出现的是心率过高"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
    }

    func testClassificationAgeWeeklyCalendarEmpty() {
        let empty = ECGClassificationAgeWeeklyCalendar.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertTrue(empty.rows.isEmpty)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))
    }

    func testMeasurementWeeklySplitWeekdayShare() {
        // 此前 4 周全在周末测（10/24、10/25、10/31、11/1），工作日占 0%；
        // 近 4 周工作日 4 条（11/16、11/17、12/7、12/8）+ 周末 1 条（12/12），占 80%；
        // 本周工作日 2 条（12/14、12/18）；未来排除
        let records = [
            record(month: 10, day: 24), record(month: 10, day: 25),
            record(month: 10, day: 31), record(month: 11, day: 1),
            record(month: 11, day: 16), record(month: 11, day: 17),
            record(month: 12, day: 7), record(month: 12, day: 8),
            record(month: 12, day: 12),
            record(month: 12, day: 14), record(month: 12, day: 18, hour: 8),
            record(month: 12, day: 25)
        ]
        let result = ECGMeasurementWeeklySplit.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.weekdayCount),
                       [0, 0, 0, 0, 2, 0, 0, 2, 2])
        XCTAssertEqual(result.weeks.map(\.weekendCount),
                       [2, 2, 0, 0, 0, 0, 0, 1, 0])
        XCTAssertEqual(result.weeks[0].weekendMeasuredDays, 2)
        XCTAssertEqual(result.weeks[7].weekdaySharePercent, 67)
        XCTAssertEqual(result.weeks.last?.weekdaySharePercent, 100)
        XCTAssertNil(result.weeks[2].weekdaySharePercent)
        XCTAssertEqual(result.totalCount, 11)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近 4 个完整周工作日约占 80%，比此前 4 周的约 0% 高约 80 个百分点"))
        XCTAssertTrue(result.weeks[2].lineText(calendar: calendar)
            .contains("没有记录"))
        XCTAssertTrue(result.weeks[7].lineText(calendar: calendar)
            .contains("工作日约占 67%"))
    }

    func testMeasurementWeeklySplitEmptyAndTooFew() {
        let empty = ECGMeasurementWeeklySplit.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertTrue(empty.summaryLine.contains("没有记录不代表心脏正常"))

        let few = ECGMeasurementWeeklySplit.summarize(
            records: [record(month: 12, day: 18, hour: 8)],
            now: now, calendar: calendar)
        XCTAssertEqual(few.totalCount, 1)
        XCTAssertTrue(few.summaryLine.contains("先不比较工作日占比"))
    }
}
