import XCTest
@testable import HealthCore

final class ReportDeepeningPhase3Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    /// 某月 1 日起连续 days 天（中午）。
    private func monthSeries(year: Int, month: Int, days: Int, value: Double)
        -> [WeeklyHealthSummary.DayValue] {
        let start = calendar.date(from: DateComponents(
            year: year, month: month, day: 1, hour: 12))!
        return (0..<days).map {
            .init(date: calendar.date(byAdding: .day, value: $0, to: start)!,
                  value: value)
        }
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      hour: Int = 12, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: 月报归档清单

    func testArchiveReadyMonthWithoutPulse() {
        // 2026 年 11 月：睡眠/步数/静息各 20 天，HRV 5 天，无把脉。
        let checklist = ReportDeepeningPhase3.monthlyArchiveChecklist(
            .init(sleepHours: monthSeries(year: 2026, month: 11, days: 20, value: 7.5),
                  steps: monthSeries(year: 2026, month: 11, days: 20, value: 8000),
                  restingHeartRate: monthSeries(year: 2026, month: 11, days: 20, value: 60),
                  hrvSDNN: monthSeries(year: 2026, month: 11, days: 5, value: 45)),
            now: now, calendar: calendar)
        XCTAssertEqual(checklist.months.count, 6)
        let november = checklist.months[0]
        XCTAssertEqual(november.year, 2026)
        XCTAssertEqual(november.month, 11)
        XCTAssertTrue(november.isCompleteMonth)
        XCTAssertEqual(november.sleepDays, 20)
        XCTAssertEqual(november.hrvDays, 5)
        XCTAssertEqual(november.pulseCount, 0)
        // 三类满 14 天即可归档，把脉没测不挡。
        XCTAssertEqual(november.status, .ready)
        XCTAssertTrue(november.line.contains("2026 年 11 月：可归档"))
        XCTAssertTrue(november.detailLine.contains("四类日指标 3 类满 14 天"))
        XCTAssertTrue(checklist.summaryLine.contains("最近 6 个完整月：1 个可归档"))
        XCTAssertTrue(checklist.summaryLine.contains("5 个暂无"))
        XCTAssertTrue(checklist.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(checklist.note.contains("暂无不等于正常"))
    }

    func testArchivePartialAndMissingMonths() {
        // 10 月只有步数 3 天（部分），其余完整月全无（暂无）。
        let checklist = ReportDeepeningPhase3.monthlyArchiveChecklist(
            .init(steps: monthSeries(year: 2026, month: 10, days: 3, value: 6000)),
            now: now, calendar: calendar)
        XCTAssertEqual(checklist.months[0].status, .missing) // 11 月
        XCTAssertTrue(checklist.months[0].detailLine.contains("暂无不等于正常"))
        XCTAssertEqual(checklist.months[1].month, 10)
        XCTAssertEqual(checklist.months[1].status, .partial)
        XCTAssertEqual(checklist.months[1].stepsDays, 3)
        XCTAssertTrue(checklist.summaryLine.contains("0 个可归档"))
        XCTAssertTrue(checklist.summaryLine.contains("1 个部分"))
        XCTAssertTrue(checklist.summaryLine.contains("缺失不等于正常"))
    }

    func testArchiveCurrentMonthCompleteDaysOnly() {
        // 本月步数：12 月 1–17 日共 17 天 + 今天 + 明天（未来），
        // 只算到昨日完整日，今天与未来不进。
        var steps = monthSeries(year: 2026, month: 12, days: 17, value: 7000)
        steps.append(.init(date: now, value: 9000))
        steps.append(.init(date: date(2026, 12, 19), value: 9000))
        let checklist = ReportDeepeningPhase3.monthlyArchiveChecklist(
            .init(steps: steps), now: now, calendar: calendar)
        let current = checklist.currentMonth
        XCTAssertEqual(current.month, 12)
        XCTAssertFalse(current.isCompleteMonth)
        XCTAssertEqual(current.stepsDays, 17)
        XCTAssertEqual(current.status, .partial) // 本月不判可归档
        XCTAssertTrue(current.title.contains("本月至今"))
        XCTAssertTrue(current.detailLine.contains("算到昨日完整日，月底再归档"))
        XCTAssertTrue(checklist.summaryLine.contains("本月还在进行，月底再归档"))
    }

    func testArchiveSameDayDuplicatesAndInvalidValues() {
        // 11 月步数：同一天两条只算一天，0 与负值不算有记录。
        var steps = monthSeries(year: 2026, month: 11, days: 10, value: 8000)
        steps.append(.init(date: date(2026, 11, 1, hour: 20), value: 9000))
        steps.append(.init(date: date(2026, 11, 15), value: 0))
        steps.append(.init(date: date(2026, 11, 16), value: -5))
        let checklist = ReportDeepeningPhase3.monthlyArchiveChecklist(
            .init(steps: steps,
                  pulseSessions: [.init(date: date(2026, 11, 3), primary: nil),
                                  .init(date: date(2026, 11, 20), primary: nil)]),
            now: now, calendar: calendar)
        let november = checklist.months[0]
        XCTAssertEqual(november.stepsDays, 10)
        XCTAssertEqual(november.pulseCount, 2)
        XCTAssertEqual(november.status, .partial)
        XCTAssertTrue(november.detailLine.contains("把脉 2 次"))
    }

    // MARK: 导出历史

    func testExportHistorySummaryAndLines() {
        let records = [
            ReportDeepeningPhase3.ExportRecord(
                date: date(2026, 11, 2, hour: 9, minute: 5),
                periodLabel: "近 30 天", fileName: "a.pdf", byteCount: 2_097_152),
            ReportDeepeningPhase3.ExportRecord(
                date: date(2026, 12, 15, hour: 21, minute: 30),
                periodLabel: "近 7 天", fileName: "b.pdf", byteCount: 131_072),
            ReportDeepeningPhase3.ExportRecord(
                date: date(2026, 12, 1, hour: 8, minute: 0),
                periodLabel: "今日", fileName: "c.pdf", byteCount: nil),
        ]
        let history = ReportDeepeningPhase3.exportHistory(
            records, now: now, calendar: calendar)
        XCTAssertEqual(history.totalCount, 3)
        XCTAssertEqual(history.thisMonthCount, 2)
        XCTAssertEqual(history.daysSinceLastExport, 3)
        XCTAssertTrue(history.summaryLine.contains("本机共导出 3 次，本月 2 次"))
        XCTAssertTrue(history.summaryLine.contains("上次导出在3 天前"))
        // 最新在前；128 KB 与 2 MB 手算。
        XCTAssertEqual(history.lines.count, 3)
        XCTAssertTrue(history.lines[0].contains("2026-12-15 21:30 · 近 7 天 · 128 KB"))
        XCTAssertTrue(history.lines[1].contains("2026-12-01 08:00 · 今日"))
        XCTAssertTrue(history.lines[2].contains("2026-11-02 09:05 · 近 30 天 · 2 MB"))
        XCTAssertTrue(history.note.contains("不含健康数值"))
        XCTAssertTrue(history.note.contains("不说明已分享"))
    }

    func testExportHistoryEmptyAndToday() {
        let empty = ReportDeepeningPhase3.exportHistory(
            [], now: now, calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertNil(empty.lastExportDate)
        XCTAssertNil(empty.daysSinceLastExport)
        XCTAssertTrue(empty.lines.isEmpty)
        XCTAssertTrue(empty.summaryLine.contains("还没有在本机导出过 PDF 报告"))

        let today = ReportDeepeningPhase3.exportHistory(
            [.init(date: date(2026, 12, 18, hour: 9), periodLabel: "近 7 天",
                   fileName: "x.pdf", byteCount: 512)],
            now: now, calendar: calendar)
        XCTAssertEqual(today.daysSinceLastExport, 0)
        XCTAssertTrue(today.summaryLine.contains("上次导出在今天"))
        XCTAssertTrue(today.lines[0].contains("1 KB")) // 不足 1 KB 按 1 KB 显示
    }

    func testExportRecordAppendLimitAndRoundtrip() {
        var records: [ReportDeepeningPhase3.ExportRecord] = []
        for day in 1...25 {
            records = ReportDeepeningPhase3.appendingExportRecord(
                .init(date: date(2026, 11, day), periodLabel: "近 7 天",
                      fileName: "f\(day).pdf", byteCount: day * 1024),
                to: records)
        }
        XCTAssertEqual(records.count, ReportDeepeningPhase3.exportHistoryLimit)
        XCTAssertEqual(records.first?.fileName, "f25.pdf") // 最新在前
        XCTAssertEqual(records.last?.fileName, "f6.pdf") // 最旧 5 条已丢

        let encoded = ReportDeepeningPhase3.encodeExportRecords(records)
        XCTAssertFalse(encoded.isEmpty)
        XCTAssertEqual(ReportDeepeningPhase3.decodeExportRecords(encoded), records)
        XCTAssertTrue(ReportDeepeningPhase3.decodeExportRecords("").isEmpty)
        XCTAssertTrue(ReportDeepeningPhase3.decodeExportRecords("不是JSON").isEmpty)
    }
}
