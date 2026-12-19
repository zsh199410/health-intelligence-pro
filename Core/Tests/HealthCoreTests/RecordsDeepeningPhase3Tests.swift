import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase3Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func entry(_ month: Int, _ day: Int, _ hour: Int = 12,
                       _ category: JournalEntry.Category,
                       title: String = "记录", detail: String = "") -> JournalEntry {
        JournalEntry(timestamp: date(month, day, hour), category: category,
                     title: title, detail: detail)
    }

    // MARK: 用药记录规律（now = 2026-12-18 周五 12 时，90 天窗自 9 月 20 日起）

    func testMedicationPatternMorningRegular() {
        // 12 月 1/3/5/7/9/11/13/15 日共 8 条：上午 7 条、晚上 1 条；
        // 记录日间隔恒为 2 天；症状/笔记不进统计；未来与窗外各排除 1 条。
        let entries = [
            entry(12, 1, 8, .medication), entry(12, 3, 8, .medication),
            entry(12, 5, 9, .medication), entry(12, 7, 8, .medication),
            entry(12, 9, 20, .medication), entry(12, 11, 8, .medication),
            entry(12, 13, 8, .medication), entry(12, 15, 8, .medication),
            entry(12, 2, 8, .symptom), entry(12, 4, 8, .note),
            entry(9, 1, 8, .medication), entry(12, 25, 8, .medication)
        ]
        let result = RecordsDeepeningPhase3.medicationPattern(
            entries: entries, now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.totalCount, 8)
        XCTAssertEqual(result.recordedDays, 8)
        XCTAssertEqual(result.periodCounts, [0, 7, 0, 1])
        XCTAssertEqual(result.mainPeriodName, "上午")
        XCTAssertEqual(result.mainPeriodShare ?? 0, 0.875, accuracy: 0.0001)
        XCTAssertEqual(result.medianGapDays ?? 0, 2, accuracy: 0.0001)
        XCTAssertEqual(result.regularityText, "间隔较规律")
        XCTAssertEqual(result.daysSinceLastRecord, 3)
        XCTAssertEqual(result.olderExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.detailLine.contains("多记在上午（占 88%）"))
        XCTAssertTrue(result.detailLine.contains("不能判断是否按医嘱用药"))
    }

    func testMedicationPatternScatteredPeriods() {
        // 12 月 1–6 日四时段分布 1/2/2/1，主时段并列取较早上午。
        let entries = [
            entry(12, 1, 2, .medication), entry(12, 2, 8, .medication),
            entry(12, 3, 14, .medication), entry(12, 4, 20, .medication),
            entry(12, 5, 8, .medication), entry(12, 6, 14, .medication)
        ]
        let result = RecordsDeepeningPhase3.medicationPattern(
            entries: entries, now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.periodCounts, [1, 2, 2, 1])
        XCTAssertEqual(result.mainPeriodName, "上午")
        XCTAssertEqual(result.medianGapDays ?? 0, 1, accuracy: 0.0001)
        XCTAssertEqual(result.daysSinceLastRecord, 12)
        XCTAssertTrue(result.detailLine.contains("记录时段较分散"))
    }

    func testMedicationPatternEmptyAndTooFew() {
        let empty = RecordsDeepeningPhase3.medicationPattern(
            entries: [entry(12, 3, 8, .symptom)], now: date(12, 18), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.mainPeriodName)
        XCTAssertNil(empty.medianGapDays)
        XCTAssertNil(empty.daysSinceLastRecord)
        XCTAssertTrue(empty.detailLine.contains("没记不等于没有用药"))

        // 只有 2 条：不判断时段规律，间隔只有 1 个不判规整。
        let few = RecordsDeepeningPhase3.medicationPattern(
            entries: [entry(12, 16, 8, .medication), entry(12, 18, 8, .medication)],
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(few.totalCount, 2)
        XCTAssertNil(few.regularityText)
        XCTAssertEqual(few.daysSinceLastRecord, 0)
        XCTAssertTrue(few.detailLine.contains("先不判断时段规律"))
    }

    // MARK: 笔记字数趋势（now = 2026-12-18 周五，本周自 12 月 14 日周一起）

    func testNoteLengthTrendDoubles() {
        // 再前 4 完整周（10/19、10/26、11/2、11/9）各 1 条 50 字；
        // 近 4 完整周（11/16、11/23、11/30、12/7）各 1 条 100 字；
        // 本周 12/15 一条 10 字、12/16 一条标题加详情去空白 4 字；
        // 症状/用药长文不进统计，未来笔记排除 1 条。
        func note(_ month: Int, _ day: Int, _ characters: Int) -> JournalEntry {
            entry(month, day, 12, .note, title: "",
                  detail: String(repeating: "字", count: characters))
        }
        let entries = [
            note(10, 19, 50), note(10, 26, 50), note(11, 2, 50), note(11, 9, 50),
            note(11, 16, 100), note(11, 23, 100), note(11, 30, 100), note(12, 7, 100),
            note(12, 15, 10),
            entry(12, 16, 12, .note, title: "a b", detail: "字 字"),
            entry(12, 8, 12, .symptom, title: "", detail: String(repeating: "痛", count: 500)),
            entry(12, 8, 12, .medication, title: "", detail: String(repeating: "药", count: 500)),
            note(12, 25, 999)
        ]
        let result = RecordsDeepeningPhase3.noteLengthTrend(
            entries: entries, now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.completeWeeks.count, 8)
        XCTAssertEqual(result.completeWeeks.first?.noteCount, 1)
        XCTAssertEqual(result.completeWeeks.first?.totalCharacters, 50)
        XCTAssertEqual(result.completeWeeks.last?.medianCharacters ?? 0, 100, accuracy: 0.0001)
        XCTAssertTrue(result.currentWeek.isCurrentWeek)
        XCTAssertEqual(result.currentWeek.noteCount, 2)
        XCTAssertEqual(result.currentWeek.totalCharacters, 14)
        XCTAssertEqual(result.currentWeek.medianCharacters ?? 0, 7, accuracy: 0.0001)
        XCTAssertEqual(result.recentMedianCharacters ?? 0, 100, accuracy: 0.0001)
        XCTAssertEqual(result.previousMedianCharacters ?? 0, 50, accuracy: 0.0001)
        XCTAssertEqual(result.changePercent ?? 0, 100, accuracy: 0.0001)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.detailLine.contains("变长约 100%"))
        XCTAssertTrue(result.detailLine.contains("不代表健康状态"))
    }

    func testNoteLengthTrendInsufficientAndEmpty() {
        // 近 4 周只有 2 条，不足 3 条不比较；无笔记周中位数为 nil 不填零。
        let entries = [
            entry(12, 7, 12, .note, title: "", detail: String(repeating: "字", count: 30)),
            entry(12, 8, 12, .note, title: "", detail: String(repeating: "字", count: 40))
        ]
        let result = RecordsDeepeningPhase3.noteLengthTrend(
            entries: entries, now: date(12, 18), calendar: calendar)
        XCTAssertNil(result.recentMedianCharacters)
        XCTAssertNil(result.changePercent)
        XCTAssertEqual(result.completeWeeks.first?.noteCount, 0)
        XCTAssertNil(result.completeWeeks.first?.medianCharacters)
        XCTAssertTrue(result.detailLine.contains("各满 3 条才比较"))

        let empty = RecordsDeepeningPhase3.noteLengthTrend(
            entries: [], now: date(12, 18), calendar: calendar)
        XCTAssertEqual(empty.currentWeek.noteCount, 0)
        XCTAssertNil(empty.changePercent)
        XCTAssertTrue(empty.detailLine.contains("还没有健康笔记"))
    }
}
