import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase8Tests: XCTestCase {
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

    // now = 2026-12-18 周五，6 个完整月为 6–11 月，本月为 12 月。

    func testSymptomMonthlyCalendar() {
        // 此前 3 月各记 2 天（上半月），最近 3 月各记 4 天（上下各 2 天），
        // 本月 3 条记 2 天；用药不进，5/31 窗口外，未来排除 1 条。
        var entries: [JournalEntry] = []
        for month in [6, 7, 8] {
            entries.append(entry(2026, month, 2, .symptom))
            entries.append(entry(2026, month, 10, .symptom))
        }
        for month in [9, 10, 11] {
            for day in [2, 9, 16, 23] {
                entries.append(entry(2026, month, day, .symptom))
            }
        }
        entries.append(entry(2026, 12, 3, .symptom))
        entries.append(entry(2026, 12, 3, .symptom))
        entries.append(entry(2026, 12, 17, .symptom))
        entries.append(entry(2026, 12, 16, .medication))
        entries.append(entry(2026, 5, 31, .symptom))
        entries.append(entry(2026, 12, 25, .symptom))
        let result = RecordsDeepeningPhase8.symptomMonthlyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.months.map(\.entryCount), [2, 2, 2, 4, 4, 4, 3])
        XCTAssertEqual(result.months.map(\.recordedDays), [2, 2, 2, 4, 4, 4, 2])
        XCTAssertEqual(result.months.map(\.firstHalfDays), [2, 2, 2, 2, 2, 2, 1])
        XCTAssertEqual(result.months.map(\.secondHalfDays), [0, 0, 0, 2, 2, 2, 1])
        XCTAssertEqual(result.months.first?.label, "2026年6月")
        XCTAssertEqual(result.months.last?.label, "本月至今（2026年12月）")
        XCTAssertEqual(result.months.last?.isCurrentMonth, true)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months.last?.lineText.contains("3 条、记了 2 天") ?? false)
        // 最近 3 月记 12 天/91 天≈13.2%，此前 6 天/92 天≈6.5%，差约 7 个百分点。
        XCTAssertTrue(result.summaryLine.contains(
            "最近 3 个完整月与此前 3 个月比，记录天数占比高约 7 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("没记不等于没有症状"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("1 条更早的记录不在这 7 个月内"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testSymptomMonthlyInsufficientAndEmpty() {
        let entries = [entry(2026, 12, 15, .symptom)]
        let result = RecordsDeepeningPhase8.symptomMonthlyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.months.map(\.entryCount), [0, 0, 0, 0, 0, 0, 1])
        XCTAssertTrue(result.months.first?.lineText.contains("没有症状记录") ?? false)
        XCTAssertTrue(result.summaryLine.contains("记录天数还少，先不比较"))

        let empty = RecordsDeepeningPhase8.symptomMonthlyCalendar(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.months.count, 7)
        XCTAssertEqual(empty.futureExcluded, 0)
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalMonthlyCalendar() {
        // 全部类别都进：6 个完整月各记 3 天，占比基本接近；本月 1 条。
        var entries: [JournalEntry] = []
        for month in [6, 7, 8, 9, 10, 11] {
            for day in [2, 10, 20] {
                entries.append(entry(2026, month, day, .note))
            }
        }
        entries.append(entry(2026, 12, 16, .medication))
        entries.append(entry(2026, 5, 31, .note))
        entries.append(entry(2026, 12, 25, .note))
        let result = RecordsDeepeningPhase8.journalMonthlyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.months.map(\.entryCount), [3, 3, 3, 3, 3, 3, 1])
        XCTAssertEqual(result.months.map(\.recordedDays), [3, 3, 3, 3, 3, 3, 1])
        XCTAssertEqual(result.months.map(\.firstHalfDays), [2, 2, 2, 2, 2, 2, 0])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains("记录天数占比基本接近"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalMonthlyBoundariesAndEmpty() {
        // 6/1 首个完整月，11/30 末个完整月下半月，12/1 本月，5/31 窗口外。
        let entries = [
            entry(2026, 6, 1, .note), entry(2026, 11, 30, .note),
            entry(2026, 12, 1, .note), entry(2026, 5, 31, .note)
        ]
        let result = RecordsDeepeningPhase8.journalMonthlyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.months.map(\.entryCount), [1, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(result.months[5].secondHalfDays, 1)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertTrue(result.months[1].lineText.contains("没有日志"))

        let empty = RecordsDeepeningPhase8.journalMonthlyCalendar(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.months.map(\.entryCount), [0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains("记录天数还少，先不比较"))
    }
}
