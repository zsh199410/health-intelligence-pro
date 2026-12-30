import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase9Tests: XCTestCase {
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

    // now = 2026-12-18 周五，3 个完整季度为 2026 年第 1–3 季度，本季度为第 4 季度。

    func testSymptomQuarterlyCalendar() {
        // 第 1、2 季度各记 10 天，第 3 季度记 20 天（首月 7、次月 7、末月 6），
        // 本季度 3 条记 2 天；用药不进，2025/12/31 窗口外，未来排除 1 条。
        var entries: [JournalEntry] = []
        for day in [2, 9, 16, 23] { entries.append(entry(2026, 1, day, .symptom)) }
        for month in [2, 3] {
            for day in [2, 9, 16] { entries.append(entry(2026, month, day, .symptom)) }
        }
        for day in [2, 9, 16, 23] { entries.append(entry(2026, 4, day, .symptom)) }
        for month in [5, 6] {
            for day in [2, 9, 16] { entries.append(entry(2026, month, day, .symptom)) }
        }
        for month in [7, 8] {
            for day in [2, 5, 9, 12, 16, 19, 23] {
                entries.append(entry(2026, month, day, .symptom))
            }
        }
        for day in [2, 5, 9, 16, 23, 30] { entries.append(entry(2026, 9, day, .symptom)) }
        entries.append(entry(2026, 12, 3, .symptom))
        entries.append(entry(2026, 12, 3, .symptom))
        entries.append(entry(2026, 12, 17, .symptom))
        entries.append(entry(2026, 12, 16, .medication))
        entries.append(entry(2025, 12, 31, .symptom))
        entries.append(entry(2026, 12, 25, .symptom))
        let result = RecordsDeepeningPhase9.symptomQuarterlyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.entryCount), [10, 10, 20, 3])
        XCTAssertEqual(result.quarters.map(\.recordedDays), [10, 10, 20, 2])
        XCTAssertEqual(result.quarters.map(\.monthRecordedDays),
                       [[4, 3, 3], [4, 3, 3], [7, 7, 6], [0, 0, 2]])
        XCTAssertEqual(result.quarters.first?.label, "2026年第1季度")
        XCTAssertEqual(result.quarters.last?.label, "本季度至今（2026年第4季度）")
        XCTAssertEqual(result.quarters.last?.isCurrentQuarter, true)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.quarters.last?.lineText.contains(
            "3 条、记了 2 天（首月 0 天、次月 0 天、末月 2 天）") ?? false)
        // 最近季记 20 天/92 天≈21.7%，上季 10 天/91 天≈11.0%，差约 11 个百分点。
        XCTAssertTrue(result.summaryLine.contains(
            "最近一个完整季度与上一个完整季度比，记录天数占比高约 11 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("没记不等于没有症状"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("1 条更早的记录不在这 4 个季度内"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testSymptomQuarterlyInsufficientAndEmpty() {
        let entries = [entry(2026, 12, 15, .symptom)]
        let result = RecordsDeepeningPhase9.symptomQuarterlyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.entryCount), [0, 0, 0, 1])
        XCTAssertTrue(result.quarters.first?.lineText.contains("没有症状记录") ?? false)
        XCTAssertTrue(result.summaryLine.contains("记录天数还少，先不比较"))

        let empty = RecordsDeepeningPhase9.symptomQuarterlyCalendar(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.quarters.count, 4)
        XCTAssertEqual(empty.futureExcluded, 0)
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalQuarterlyCalendar() {
        // 全部类别都进：3 个完整季度每月各记 5 天、每季 15 天，占比基本接近；
        // 本季度用药 1 条。
        var entries: [JournalEntry] = []
        for month in 1...9 {
            for day in [2, 6, 10, 14, 18] {
                entries.append(entry(2026, month, day, .note))
            }
        }
        entries.append(entry(2026, 12, 16, .medication))
        entries.append(entry(2025, 12, 31, .note))
        entries.append(entry(2026, 12, 25, .note))
        let result = RecordsDeepeningPhase9.journalQuarterlyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.entryCount), [15, 15, 15, 1])
        XCTAssertEqual(result.quarters.map(\.recordedDays), [15, 15, 15, 1])
        XCTAssertEqual(result.quarters.map(\.monthRecordedDays),
                       [[5, 5, 5], [5, 5, 5], [5, 5, 5], [0, 0, 1]])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        // 最近季 15 天/92 天≈16.3%，上季 15 天/91 天≈16.5%，基本接近。
        XCTAssertTrue(result.summaryLine.contains("记录天数占比基本接近"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalQuarterlyBoundariesAndEmpty() {
        // 1/1 首个完整季度首月，9/30 末个完整季度末月，10/1 本季度首月，
        // 2025/12/31 窗口外。
        let entries = [
            entry(2026, 1, 1, .note), entry(2026, 9, 30, .note),
            entry(2026, 10, 1, .note), entry(2025, 12, 31, .note)
        ]
        let result = RecordsDeepeningPhase9.journalQuarterlyCalendar(
            entries: entries, now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.entryCount), [1, 0, 1, 1])
        XCTAssertEqual(result.quarters.map(\.monthRecordedDays),
                       [[1, 0, 0], [0, 0, 0], [0, 0, 1], [1, 0, 0]])
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertTrue(result.quarters[1].lineText.contains("没有日志"))
        XCTAssertTrue(result.summaryLine.contains("记录天数还少，先不比较"))

        let empty = RecordsDeepeningPhase9.journalQuarterlyCalendar(
            entries: [], now: date(2026, 12, 18), calendar: calendar)
        XCTAssertEqual(empty.quarters.map(\.entryCount), [0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains("记录天数还少，先不比较"))
    }
}
