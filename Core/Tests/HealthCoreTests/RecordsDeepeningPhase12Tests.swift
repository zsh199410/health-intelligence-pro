import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase12Tests: XCTestCase {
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
    // 共 90 个完整日（工作日 64 天、周末 26 天），今天不进窗口。

    func testSymptomWeekdayWeekendCalendar() {
        // 工作日 5 条记 4 天（12/17 周四两条）、周末 4 条记 3 天
        //（12/12 周六两条）；用药不进，窗口外/今天/未来各 1 条。
        let entries = [
            entry(12, 17, 8, .symptom), entry(12, 17, 9, .symptom),
            entry(12, 16, 7, .symptom),
            entry(12, 15, 12, .symptom), entry(12, 14, 13, .symptom),
            entry(12, 13, 19, .symptom),
            entry(12, 12, 20, .symptom), entry(12, 12, 21, .symptom),
            entry(12, 6, 10, .symptom),
            entry(12, 16, 8, .medication),
            entry(9, 18, 8, .symptom),
            entry(12, 18, 8, .symptom),
            entry(12, 25, 12, .symptom)
        ]
        let result = RecordsDeepeningPhase12.symptomWeekdayWeekendCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.sides.map(\.count), [5, 4])
        XCTAssertEqual(result.sides.map(\.recordedDays), [4, 3])
        XCTAssertEqual(result.sides.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.sides.map(\.sharePercent), [56, 44])
        XCTAssertEqual(result.totalCount, 9)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.sides.first?.lineText.contains(
            "工作日（周一至周五）：5 条（4 天） · 占全部 56%") ?? false)
        XCTAssertTrue(result.sides.first?.lineText.contains(
            "该边 64 天里有记 4 天") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "近 90 个完整日共 9 条症状记录（工作日 64 天、周末 26 天）"))
        XCTAssertTrue(result.summaryLine.contains("只按星期几分，法定节假日与调休不识别"))
        XCTAssertTrue(result.summaryLine.contains("两边天数不同，条数不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不一定是症状开始的时刻"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("某一边没记不代表那几天没有症状"))
        XCTAssertTrue(result.summaryLine.contains("症状持续或加重请及时就医"))
        XCTAssertTrue(result.summaryLine.contains("另有 1 条在近 90 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains("有 1 条记录时间在未来"))
    }

    func testSymptomWeekdayWeekendBoundariesAndMissing() {
        // 9/19 周六窗口首日算周末、12/11 周五 23 时与 12/14 周一
        // 0 时算工作日、12/12 周六 0 时与 12/13 周日 23 时算周末；
        // 9/18 窗口外，12/18 今天。
        let entries = [
            entry(9, 19, 6, .symptom),
            entry(12, 11, 23, .symptom), entry(12, 14, 0, .symptom),
            entry(12, 12, 0, .symptom), entry(12, 13, 23, .symptom),
            entry(9, 18, 23, .symptom), entry(12, 18, 8, .symptom)
        ]
        let result = RecordsDeepeningPhase12.symptomWeekdayWeekendCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.sides.map(\.count), [2, 3])
        XCTAssertEqual(result.sides.map(\.sharePercent), [40, 60])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)

        // 只有工作日：周末逐边点名，空边占比为 0 而非 nil
        //（窗口内有记录时占比可算）。
        let onlyWeekday = RecordsDeepeningPhase12.symptomWeekdayWeekendCalendar(
            entries: [entry(12, 17, 8, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyWeekday.sides.map(\.sharePercent), [100, 0])
        XCTAssertTrue(onlyWeekday.summaryLine.contains("周末暂无记录"))
        XCTAssertTrue(onlyWeekday.sides.last?.lineText.contains(
            "周末（周六、周日）：没有记录") ?? false)

        // 空态占比 nil，不填零。
        let empty = RecordsDeepeningPhase12.symptomWeekdayWeekendCalendar(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.sides.map(\.sharePercent), [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("症状工作日周末无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalWeekdayWeekendCalendar() {
        // 全部类别都进：工作日 6 条记 5 天（12/17 两条）、
        // 周末 4 条记 3 天（12/12 两条）；窗口外/今天/未来各 1 条。
        let entries = [
            entry(12, 17, 8, .note), entry(12, 17, 9, .symptom),
            entry(12, 16, 7, .medication), entry(12, 15, 10, .note),
            entry(12, 14, 13, .symptom), entry(12, 11, 20, .note),
            entry(12, 13, 12, .note),
            entry(12, 12, 19, .note), entry(12, 12, 20, .symptom),
            entry(12, 6, 21, .medication),
            entry(9, 18, 8, .note),
            entry(12, 18, 8, .note),
            entry(12, 25, 12, .note)
        ]
        let result = RecordsDeepeningPhase12.journalWeekdayWeekendCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.sides.map(\.count), [6, 4])
        XCTAssertEqual(result.sides.map(\.recordedDays), [5, 3])
        XCTAssertEqual(result.sides.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.sides.map(\.sharePercent), [60, 40])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近 90 个完整日共 10 条日志（工作日 64 天、周末 26 天）"))
        XCTAssertTrue(result.summaryLine.contains("工作日与周末只看记录习惯"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalWeekdayWeekendBoundariesAndEmpty() {
        // 9/19 周六窗口首日算周末；只有今天不进窗口。
        let result = RecordsDeepeningPhase12.journalWeekdayWeekendCalendar(
            entries: [entry(9, 19, 6, .note), entry(12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.sides.map(\.count), [0, 1])
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains("工作日暂无记录"))

        let empty = RecordsDeepeningPhase12.journalWeekdayWeekendCalendar(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.sides.map(\.sharePercent), [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("日志工作日周末无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("久没记录不代表相关问题消失"))

        // 只有今天：窗口内为零，今天单列明示。
        let onlyToday = RecordsDeepeningPhase12.journalWeekdayWeekendCalendar(
            entries: [entry(12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyToday.totalCount, 0)
        XCTAssertEqual(onlyToday.todayExcluded, 1)
        XCTAssertTrue(onlyToday.summaryLine.contains("今天的 1 条还没过完完整日"))
    }
}
