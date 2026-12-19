import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase7Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day,
                                           hour: 12))!
    }

    private func entry(_ year: Int, _ month: Int, _ day: Int,
                       _ category: JournalEntry.Category) -> JournalEntry {
        JournalEntry(timestamp: date(year, month, day), category: category,
                     title: "记录", detail: "")
    }

    // now = 2026-12-18 周五，本周自周一 12/14 起，8 完整周自 10/19 起。

    func testSymptomWeeklyCalendar() {
        // 此前 4 周各记 1 天，最近 4 周各记 2 天，本周 3 条记 2 天；
        // 用药不进，10/18 在窗口外，未来排除 1 条。
        let entries = [
            entry(2026, 10, 20, .symptom), entry(2026, 10, 27, .symptom),
            entry(2026, 11, 3, .symptom), entry(2026, 11, 10, .symptom),
            entry(2026, 11, 17, .symptom), entry(2026, 11, 19, .symptom),
            entry(2026, 11, 24, .symptom), entry(2026, 11, 26, .symptom),
            entry(2026, 12, 1, .symptom), entry(2026, 12, 3, .symptom),
            entry(2026, 12, 8, .symptom), entry(2026, 12, 10, .symptom),
            entry(2026, 12, 15, .symptom), entry(2026, 12, 15, .symptom),
            entry(2026, 12, 17, .symptom),
            entry(2026, 12, 16, .medication),
            entry(2026, 10, 18, .symptom), entry(2026, 12, 25, .symptom)
        ]
        let result = RecordsDeepeningPhase7.symptomWeeklyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.entryCount), [1, 1, 1, 1, 2, 2, 2, 2, 3])
        XCTAssertEqual(result.weeks.map(\.recordedDays), [1, 1, 1, 1, 2, 2, 2, 2, 2])
        XCTAssertEqual(result.weeks.first?.label, "10月19日那周")
        XCTAssertEqual(result.weeks.last?.label, "本周（12月14日起）")
        XCTAssertEqual(result.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.weeks.last?.lineText.contains("3 条、记了 2 天") ?? false)
        // 最近 4 周记 8 天、此前 4 周记 4 天，差 4/28 ≈ 14 个百分点。
        XCTAssertTrue(result.summaryLine.contains(
            "最近 4 个完整周与此前 4 周比，记录天数占比高约 14 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("没记不等于没有症状"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("1 条更早的记录不在这 9 周内"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testSymptomWeeklyInsufficientAndEmpty() {
        let entries = [entry(2026, 12, 15, .symptom)]
        let result = RecordsDeepeningPhase7.symptomWeeklyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.entryCount), [0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertTrue(result.weeks.first?.lineText.contains("没有症状记录") ?? false)
        XCTAssertTrue(result.summaryLine.contains("记录天数还少，先不比较"))

        let empty = RecordsDeepeningPhase7.symptomWeeklyCalendar(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.weeks.count, 9)
        XCTAssertEqual(empty.futureExcluded, 0)
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalWeeklyCalendar() {
        // 全部类别都进：此前 4 周各 2 天、最近 4 周各 2 天，占比基本接近；
        // 本周 1 条。窗口外与未来各 1 条。
        var entries: [JournalEntry] = []
        for (month, day) in [(10, 20), (10, 22), (10, 27), (10, 29),
                             (11, 3), (11, 5), (11, 10), (11, 12),
                             (11, 17), (11, 19), (11, 24), (11, 26),
                             (12, 1), (12, 3), (12, 8), (12, 10)] {
            entries.append(entry(2026, month, day, .note))
        }
        entries.append(entry(2026, 12, 16, .medication))
        entries.append(entry(2026, 10, 18, .note))
        entries.append(entry(2026, 12, 25, .note))
        let result = RecordsDeepeningPhase7.journalWeeklyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.entryCount), [2, 2, 2, 2, 2, 2, 2, 2, 1])
        XCTAssertEqual(result.weeks.map(\.recordedDays), [2, 2, 2, 2, 2, 2, 2, 2, 1])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains("记录天数占比基本接近"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalWeeklyBoundariesAndEmpty() {
        // 10/19 是首个完整周周一，12/13 是末个完整周周日，
        // 12/14 本周周一，10/18 窗口外。
        let entries = [
            entry(2026, 10, 19, .note), entry(2026, 12, 13, .note),
            entry(2026, 12, 14, .note), entry(2026, 10, 18, .note)
        ]
        let result = RecordsDeepeningPhase7.journalWeeklyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.entryCount), [1, 0, 0, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertTrue(result.weeks[1].lineText.contains("没有日志"))

        let empty = RecordsDeepeningPhase7.journalWeeklyCalendar(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.weeks.map(\.entryCount), [0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains("记录天数还少，先不比较"))
    }
}
