import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase10Tests: XCTestCase {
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

    // now = 2026-12-18 周五，上一个完整自然年为 2025 年，本年为 2026 年。

    func testSymptomAnnualCalendar() {
        // 2025 年每季记 4 天共 16 条；2026 年前三季各记 2 天、
        // 第四季 3 条记 2 天；用药不进，2024/12/31 窗口外，未来排除 1 条。
        var entries: [JournalEntry] = []
        for month in [1, 4, 7, 10] {
            for day in [2, 9, 16, 23] { entries.append(entry(2025, month, day, .symptom)) }
        }
        for month in [1, 4, 7] {
            for day in [2, 16] { entries.append(entry(2026, month, day, .symptom)) }
        }
        entries.append(entry(2026, 12, 3, .symptom))
        entries.append(entry(2026, 12, 3, .symptom))
        entries.append(entry(2026, 12, 17, .symptom))
        entries.append(entry(2026, 12, 16, .medication))
        entries.append(entry(2024, 12, 31, .symptom))
        entries.append(entry(2026, 12, 25, .symptom))
        let result = RecordsDeepeningPhase10.symptomAnnualCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.years.map(\.entryCount), [16, 9])
        XCTAssertEqual(result.years.map(\.recordedDays), [16, 8])
        XCTAssertEqual(result.years.map(\.quarterRecordedDays),
                       [[4, 4, 4, 4], [2, 2, 2, 2]])
        XCTAssertEqual(result.years.first?.label, "2025年")
        XCTAssertEqual(result.years.last?.label, "本年至今（2026年）")
        XCTAssertEqual(result.years.last?.isCurrentYear, true)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.years.last?.lineText.contains(
            "9 条、记了 8 天（年内四季 2/2/2/2 天）") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "上一年 16 条、记了 16 天；本年至今 9 条、记了 8 天"))
        XCTAssertTrue(result.summaryLine.contains("本年还没过完，不能与整年直接比"))
        XCTAssertTrue(result.summaryLine.contains("没记不等于没有症状"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("1 条更早的记录不在这两年内"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testSymptomAnnualInsufficientAndEmpty() {
        let entries = [entry(2026, 12, 15, .symptom)]
        let result = RecordsDeepeningPhase10.symptomAnnualCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.years.map(\.entryCount), [0, 1])
        XCTAssertTrue(result.years.first?.lineText.contains("没有症状记录") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "上一年 0 条、记了 0 天；本年至今 1 条、记了 1 天"))

        let empty = RecordsDeepeningPhase10.symptomAnnualCalendar(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.years.count, 2)
        XCTAssertEqual(empty.futureExcluded, 0)
        XCTAssertTrue(empty.summaryLine.contains("上一年和本年至今都暂无记录"))
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalAnnualCalendar() {
        // 全部类别都进：2025 年每季记 3 天共 12 条，
        // 2026 年仅第四季用药 1 条；窗口外/未来各 1 条。
        var entries: [JournalEntry] = []
        for month in [2, 5, 8, 11] {
            for day in [2, 10, 18] { entries.append(entry(2025, month, day, .note)) }
        }
        entries.append(entry(2026, 12, 16, .medication))
        entries.append(entry(2024, 12, 31, .note))
        entries.append(entry(2026, 12, 25, .note))
        let result = RecordsDeepeningPhase10.journalAnnualCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.years.map(\.entryCount), [12, 1])
        XCTAssertEqual(result.years.map(\.recordedDays), [12, 1])
        XCTAssertEqual(result.years.map(\.quarterRecordedDays),
                       [[3, 3, 3, 3], [0, 0, 0, 1]])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "上一年 12 条、记了 12 天；本年至今 1 条、记了 1 天"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalAnnualBoundariesAndEmpty() {
        // 2025/1/1 上一年首日，2025/12/31 上一年末日，
        // 2026/1/1 本年首日，2024/12/31 窗口外。
        let entries = [
            entry(2025, 1, 1, .note), entry(2025, 12, 31, .note),
            entry(2026, 1, 1, .note), entry(2024, 12, 31, .note)
        ]
        let result = RecordsDeepeningPhase10.journalAnnualCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.years.map(\.entryCount), [2, 1])
        XCTAssertEqual(result.years.map(\.quarterRecordedDays),
                       [[1, 0, 0, 1], [1, 0, 0, 0]])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertTrue(result.summaryLine.contains("本年还没过完，不能与整年直接比"))

        let empty = RecordsDeepeningPhase10.journalAnnualCalendar(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.years.map(\.entryCount), [0, 0])
        XCTAssertTrue(empty.years.first?.lineText.contains("没有日志") ?? false)
        XCTAssertTrue(empty.summaryLine.contains("上一年和本年至今都暂无记录"))
    }
}
