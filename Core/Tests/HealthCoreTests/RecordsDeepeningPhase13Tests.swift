import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase13Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day,
                                           hour: hour))!
    }

    private func entry(_ month: Int, _ day: Int, _ hour: Int,
                       _ category: JournalEntry.Category) -> JournalEntry {
        JournalEntry(timestamp: date(2026, month, day, hour), category: category,
                     title: "记录", detail: "")
    }

    // now = 2026-12-18 周五 12 时，窗口为 9 月 19 日至 12 月 17 日
    // 共 90 个完整日（周一至周日各 13、13、13、13、12、13、13 天），
    // 今天不进窗口。

    func testSymptomWeekdayCalendar() {
        // 逐天条数 [2,1,1,2,1,2,1] 共 10 条（周一/周四/周六
        // 同日两条各算一天）；用药不进，窗口外/今天/未来各 1 条。
        let entries = [
            entry(12, 14, 8, .symptom), entry(12, 14, 9, .symptom),
            entry(12, 15, 7, .symptom),
            entry(12, 16, 12, .symptom),
            entry(12, 17, 8, .symptom), entry(12, 17, 20, .symptom),
            entry(12, 11, 13, .symptom),
            entry(12, 12, 19, .symptom), entry(12, 12, 21, .symptom),
            entry(12, 13, 10, .symptom),
            entry(12, 16, 8, .medication),
            entry(9, 18, 8, .symptom),
            entry(12, 18, 8, .symptom),
            entry(12, 25, 12, .symptom)
        ]
        let result = RecordsDeepeningPhase13.symptomWeekdayCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.days.map(\.count), [2, 1, 1, 2, 1, 2, 1])
        XCTAssertEqual(result.days.map(\.recordedDays), [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.days.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.sharePercent),
                       [20, 10, 10, 20, 10, 20, 10])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.days.first?.lineText.contains(
            "周一：2 条（1 天） · 占全部 20%") ?? false)
        XCTAssertTrue(result.days.first?.lineText.contains(
            "该星期 13 天里有记 1 天") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "近 90 个完整日共 10 条症状记录（窗口内周一至周日各 13、13、13、13、12、13、13 天）"))
        XCTAssertTrue(result.summaryLine.contains("只按星期几分，法定节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains("各星期天数不同，条数不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不一定是症状开始的时刻"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("某天没记不代表那个星期几没有症状"))
        XCTAssertTrue(result.summaryLine.contains("症状持续或加重请及时就医"))
        XCTAssertTrue(result.summaryLine.contains("另有 1 条在近 90 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains("有 1 条记录时间在未来"))
    }

    func testSymptomWeekdayBoundariesAndMissing() {
        // 9/19 周六窗口首日、12/11 周五 23 时、12/14 周一 0 时、
        // 12/12 周六 0 时、12/13 周日 23 时；9/18 窗口外，12/18 今天。
        let entries = [
            entry(9, 19, 6, .symptom),
            entry(12, 11, 23, .symptom), entry(12, 14, 0, .symptom),
            entry(12, 12, 0, .symptom), entry(12, 13, 23, .symptom),
            entry(9, 18, 23, .symptom), entry(12, 18, 8, .symptom)
        ]
        let result = RecordsDeepeningPhase13.symptomWeekdayCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.days.map(\.count), [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(result.days.map(\.sharePercent),
                       [20, 0, 0, 0, 20, 40, 20])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains("周二、周三、周四暂无记录"))

        // 只有周一：其余六天逐天点名，空天占比为 0 而非 nil
        //（窗口内有记录时占比可算）。
        let onlyMonday = RecordsDeepeningPhase13.symptomWeekdayCalendar(
            entries: [entry(12, 14, 8, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyMonday.days.map(\.sharePercent),
                       [100, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(onlyMonday.summaryLine.contains(
            "周二、周三、周四、周五、周六、周日暂无记录"))
        XCTAssertTrue(onlyMonday.days[1].lineText.contains(
            "周二：没有记录"))

        // 空态占比 nil，不填零。
        let empty = RecordsDeepeningPhase13.symptomWeekdayCalendar(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.days.map(\.sharePercent),
                       [nil, nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("症状星期几无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalWeekdayCalendar() {
        // 全部类别都进：逐天条数 [2,1,1,2,1,2,1] 共 10 条，
        // 周四两条分在 12/10 与 12/17 两天，周一/周六同日两条；
        // 窗口外/今天/未来各 1 条。
        let entries = [
            entry(12, 14, 8, .note), entry(12, 14, 9, .symptom),
            entry(12, 15, 7, .medication),
            entry(12, 16, 10, .note),
            entry(12, 10, 8, .note), entry(12, 17, 13, .symptom),
            entry(12, 11, 20, .note),
            entry(12, 12, 19, .note), entry(12, 12, 20, .symptom),
            entry(12, 13, 21, .medication),
            entry(9, 18, 8, .note),
            entry(12, 18, 8, .note),
            entry(12, 25, 12, .note)
        ]
        let result = RecordsDeepeningPhase13.journalWeekdayCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.days.map(\.count), [2, 1, 1, 2, 1, 2, 1])
        XCTAssertEqual(result.days.map(\.recordedDays), [1, 1, 1, 2, 1, 1, 1])
        XCTAssertEqual(result.days.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.sharePercent),
                       [20, 10, 10, 20, 10, 20, 10])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近 90 个完整日共 10 条日志（窗口内周一至周日各 13、13、13、13、12、13、13 天）"))
        XCTAssertTrue(result.summaryLine.contains("星期几只看记录习惯"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalWeekdayBoundariesAndEmpty() {
        // 9/19 周六窗口首日；只有今天不进窗口。
        let result = RecordsDeepeningPhase13.journalWeekdayCalendar(
            entries: [entry(9, 19, 6, .note), entry(12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.days.map(\.count), [0, 0, 0, 0, 0, 1, 0])
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "周一、周二、周三、周四、周五、周日暂无记录"))

        let empty = RecordsDeepeningPhase13.journalWeekdayCalendar(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.days.map(\.sharePercent),
                       [nil, nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("日志星期几无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("久没记录不代表相关问题消失"))

        // 只有今天：窗口内为零，今天单列明示。
        let onlyToday = RecordsDeepeningPhase13.journalWeekdayCalendar(
            entries: [entry(12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyToday.totalCount, 0)
        XCTAssertEqual(onlyToday.todayExcluded, 1)
        XCTAssertTrue(onlyToday.summaryLine.contains("今天的 1 条还没过完完整日"))
    }
}
