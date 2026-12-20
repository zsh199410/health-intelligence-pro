import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase11Tests: XCTestCase {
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
    // 共 90 个完整日，今天不进窗口。

    func testSymptomDaypartCalendar() {
        // 晨 3 条记 2 天（12/17 两条）、午 2 条、晚 4 条（含周末 2 条）、
        // 夜 1 条；12/10 23 时属于晚段，12/9 2 时属于夜段；其余排除各 1 条。
        let entries = [
            entry(12, 17, 8, .symptom), entry(12, 17, 9, .symptom),
            entry(12, 16, 7, .symptom),
            entry(12, 15, 12, .symptom), entry(12, 14, 13, .symptom),
            entry(12, 13, 19, .symptom), entry(12, 12, 20, .symptom),
            entry(12, 11, 21, .symptom),
            entry(12, 10, 23, .symptom), entry(12, 9, 2, .symptom),
            entry(12, 16, 8, .medication),
            entry(9, 18, 8, .symptom),
            entry(12, 18, 8, .symptom),
            entry(12, 25, 12, .symptom)
        ]
        let result = RecordsDeepeningPhase11.symptomDaypartCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [3, 2, 4, 1])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 2, 4, 1])
        XCTAssertEqual(result.segments.map(\.sharePercent), [30, 20, 40, 10])
        XCTAssertEqual(result.segments.map(\.weekdayCount), [3, 2, 2, 1])
        XCTAssertEqual(result.segments.map(\.weekendCount), [0, 0, 2, 0])
        XCTAssertEqual(result.totalCount, 10)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments.first?.lineText.contains(
            "晨间（6–12时）：3 条（2 天） · 占全部 30%") ?? false)
        // 晚间 4 条，高于晨间 3 条；最集中为晚间。
        XCTAssertTrue(result.summaryLine.contains(
            "近 90 个完整日共 10 条症状记录 · 记录最集中在晚间（4 条，占 40%）"))
        XCTAssertTrue(result.summaryLine.contains("不一定是症状开始的时刻"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("某个时段没记不代表那个时段没有症状"))
        XCTAssertTrue(result.summaryLine.contains("症状持续或加重请及时就医"))
        XCTAssertTrue(result.summaryLine.contains("另有 1 条在近 90 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains("有 1 条记录时间在未来"))
    }

    func testSymptomDaypartBoundariesAndMissing() {
        // 9/19 窗口首日 6 时晨段、12 时午段、18 时晚段、0 时夜段
        // （日志零点是记录时刻，按夜间计）；9/18 窗口外，12/18 今天。
        let entries = [
            entry(9, 19, 6, .symptom), entry(10, 1, 12, .symptom),
            entry(11, 1, 18, .symptom), entry(12, 1, 0, .symptom),
            entry(9, 18, 23, .symptom), entry(12, 18, 8, .symptom)
        ]
        let result = RecordsDeepeningPhase11.symptomDaypartCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [1, 1, 1, 1])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)

        // 只有晨段：其余三段逐段点名，空段占比为 0 而非 nil
        //（窗口内有记录时占比可算）。
        let onlyMorning = RecordsDeepeningPhase11.symptomDaypartCalendar(
            entries: [entry(12, 17, 8, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyMorning.segments.map(\.sharePercent), [100, 0, 0, 0])
        XCTAssertTrue(onlyMorning.summaryLine.contains("午间、晚间、夜间暂无记录"))
        XCTAssertTrue(onlyMorning.segments.last?.lineText.contains(
            "夜间（0–6时）：没有记录") ?? false)

        // 空态占比 nil，不填零。
        let empty = RecordsDeepeningPhase11.symptomDaypartCalendar(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.sharePercent), [nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("症状时段无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalDaypartCalendar() {
        // 全部类别都进：晨 4 条记 3 天、午 2 条（周末 1）、
        // 晚 4 条（周末 1）、夜 1 条；12/9 23 时属于晚段，12/8 2 时属于夜段。
        let entries = [
            entry(12, 17, 8, .note), entry(12, 17, 9, .symptom),
            entry(12, 16, 7, .medication), entry(12, 15, 10, .note),
            entry(12, 13, 12, .note), entry(12, 14, 13, .symptom),
            entry(12, 12, 19, .note), entry(12, 11, 20, .symptom),
            entry(12, 10, 21, .medication),
            entry(12, 9, 23, .note), entry(12, 8, 2, .symptom),
            entry(9, 18, 8, .note),
            entry(12, 18, 8, .note),
            entry(12, 25, 12, .note)
        ]
        let result = RecordsDeepeningPhase11.journalDaypartCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [4, 2, 4, 1])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 2, 4, 1])
        XCTAssertEqual(result.segments.map(\.sharePercent), [36, 18, 36, 9])
        XCTAssertEqual(result.segments.map(\.weekdayCount), [4, 1, 3, 1])
        XCTAssertEqual(result.segments.map(\.weekendCount), [0, 1, 1, 0])
        XCTAssertEqual(result.totalCount, 11)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近 90 个完整日共 11 条日志 · 记录最集中在晨间（4 条，占 36%）"))
        XCTAssertTrue(result.summaryLine.contains("时段只看记录习惯"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalDaypartBoundariesAndEmpty() {
        // 9/19 周六窗口首日晨段算周末；只有今天不进窗口。
        let result = RecordsDeepeningPhase11.journalDaypartCalendar(
            entries: [entry(9, 19, 6, .note), entry(12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [1, 0, 0, 0])
        XCTAssertEqual(result.segments.first?.weekendCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains("午间、晚间、夜间暂无记录"))

        let empty = RecordsDeepeningPhase11.journalDaypartCalendar(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.sharePercent), [nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("日志时段无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("久没记录不代表相关问题消失"))

        // 只有今天：窗口内为零，今天单列明示。
        let onlyToday = RecordsDeepeningPhase11.journalDaypartCalendar(
            entries: [entry(12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyToday.totalCount, 0)
        XCTAssertEqual(onlyToday.todayExcluded, 1)
        XCTAssertTrue(onlyToday.summaryLine.contains("今天的 1 条还没过完完整日"))
    }
}
