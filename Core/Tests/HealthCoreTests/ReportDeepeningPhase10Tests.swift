import XCTest
@testable import HealthCore

final class ReportDeepeningPhase10Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核；上一个完整自然年
    /// 2025 年共 365 天，本年完整日 1/1–12/17 共 351 天）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour))!
    }

    private func series(from start: Date, days: Int, value: Double)
        -> [WeeklyHealthSummary.DayValue] {
        (0..<days).map {
            .init(date: calendar.date(byAdding: .day, value: $0, to: start)!,
                  value: value)
        }
    }

    // MARK: 完整度年度

    func testCompletenessAnnualCalendar() {
        // 2025 年四类全满（365/365=100%，年内四季均 100%）；
        // 本年完整日 351 天四类各 175 天（175/351≈50%），
        // 年内第 1 季度 90 天全满 100%、第 2 季度 85/91≈93%、
        // 第 3/4 季度 0%。
        func allCategories(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2025, 1, 1), days: 365, value: value)
                + series(from: date(2026, 1, 1), days: 175, value: value)
        }
        var steps = allCategories(8000)
        steps.append(.init(date: date(2026, 12, 18, hour: 8), value: 8000)) // 今天不计
        steps.append(.init(date: date(2026, 12, 19), value: 8000)) // 未来
        let result = ReportDeepeningPhase10.completenessAnnualCalendar(
            .init(sleepHours: allCategories(7.5), steps: steps,
                  restingHeartRate: allCategories(60),
                  hrvSDNN: allCategories(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(result.years.count, 2)
        XCTAssertEqual(result.years.map(\.completeDayCount), [365, 351])
        XCTAssertEqual(result.years.map(\.coveragePercent), [100, 50])
        XCTAssertEqual(result.years.map(\.recordedDays), [365, 175])
        XCTAssertEqual(result.years[0].quarterPercents, [100, 100, 100, 100])
        XCTAssertEqual(result.years[1].quarterPercents, [100, 93, 0, 0])
        XCTAssertEqual(result.years.first?.label, "2025年")
        XCTAssertEqual(result.years.last?.label, "本年至今（2026年）")
        XCTAssertTrue(result.years.last?.isCurrentYear == true)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.years[1].line.contains(
            "本年至今（2026年）：覆盖完整度 50%（351 个完整日里 175 天"))
        XCTAssertTrue(result.years[1].line.contains(
            "年内第1季度 100%、第2季度 93%、第3季度 0%、第4季度 0%"))
        XCTAssertTrue(result.summaryLine.contains(
            "本年至今覆盖完整度 50%（算到昨日完整日），本年还没过完"))
        XCTAssertTrue(result.summaryLine.contains(
            "单独列出不与整年比，两年不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
        XCTAssertTrue(result.note.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("两年不直接比多少"))
        XCTAssertTrue(result.note.contains("覆盖低不等于不正常"))
    }

    func testCompletenessAnnualPreviousOnlyEmptyAndYearStart() {
        // 只有上一年步数 10 天：占比 (10/365)/4≈1%，本年暂无。
        let previousOnly = ReportDeepeningPhase10.completenessAnnualCalendar(
            .init(steps: series(from: date(2025, 1, 1), days: 10, value: 6000)),
            now: now, calendar: calendar)
        XCTAssertEqual(previousOnly.years.map(\.coveragePercent), [1, 0])
        XCTAssertEqual(previousOnly.years.map(\.recordedDays), [10, 0])
        XCTAssertTrue(previousOnly.years[1].line.contains("暂无可读取记录"))
        XCTAssertTrue(previousOnly.summaryLine.contains(
            "本年至今暂无可读取记录，上一年逐年列出"))
        XCTAssertTrue(previousOnly.summaryLine.contains("暂无不等于正常"))

        let empty = ReportDeepeningPhase10.completenessAnnualCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.years.map(\.coveragePercent), [0, 0])
        XCTAssertTrue(empty.summaryLine.contains(
            "上一年与本年至今暂无可读取记录"))
        XCTAssertTrue(empty.summaryLine.contains("暂无不等于正常"))

        // 年初（2026-01-01 中午）：本年还没有完整日，四季均无完整日。
        let yearStart = ReportDeepeningPhase10.completenessAnnualCalendar(
            .init(), now: date(2026, 1, 1), calendar: calendar)
        XCTAssertEqual(yearStart.years.map(\.completeDayCount), [365, 0])
        XCTAssertEqual(yearStart.years[1].quarterPercents,
                       [nil, nil, nil, nil])
        XCTAssertTrue(yearStart.years[1].line.contains(
            "本年至今（2026年）：本年还没有完整日，先不算完整度"))
        XCTAssertTrue(yearStart.summaryLine.contains("本年还没有完整日"))
    }

    // MARK: 归档年度

    func testArchiveAnnualCalendar() {
        // 2025 年四类全满，逐类满 168 天可归档，年内四季
        // 至少一类有记录 90/91/92/92 天；本年睡眠 2 天 + 把脉
        // 1 次，只判部分、不判可归档。
        func ready(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2025, 1, 1), days: 365, value: value)
        }
        var sleep = ready(7.5)
        sleep += series(from: date(2026, 10, 1), days: 2, value: 7.5)
        let result = ReportDeepeningPhase10.archiveAnnualCalendar(
            .init(sleepHours: sleep, steps: ready(8000),
                  restingHeartRate: ready(60), hrvSDNN: ready(45),
                  pulseSessions: [.init(date: date(2026, 11, 15))]),
            now: now, calendar: calendar)
        XCTAssertEqual(result.years.count, 2)
        XCTAssertEqual(result.years.map(\.status), [.ready, .partial])
        XCTAssertEqual(result.years[0].sleepDays, 365)
        XCTAssertEqual(result.years[0].quarterRecordedDays, [90, 91, 92, 92])
        XCTAssertEqual(result.years[1].sleepDays, 2)
        XCTAssertEqual(result.years[1].pulseCount, 1)
        XCTAssertTrue(result.years[0].line.contains(
            "2025年：可归档 · 睡眠 365 天、步数 365 天"))
        XCTAssertTrue(result.years[0].line.contains("四类日指标 4 类满 168 天"))
        XCTAssertTrue(result.years[0].line.contains(
            "年内四季至少一类有记录 90/91/92/92 天"))
        XCTAssertTrue(result.years[1].line.contains(
            "本年至今（2026年）：部分 · 睡眠 2 天"))
        XCTAssertTrue(result.years[1].line.contains("算到昨日完整日，年末再归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "上一个完整自然年为可归档；本年还没过完不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("本年未过完不判可归档"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("把脉次数只展示、不作归档门槛"))
    }

    func testArchiveAnnualBoundariesAndEmpty() {
        // 年边界：2024/12/31 窗口外、2025/1/1 与 2025/12/31 属
        // 上一年、2026/1/1 属本年、2026/12/18 今天不计。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2024, 12, 31), value: 6000),
            .init(date: date(2025, 1, 1), value: 6000),
            .init(date: date(2025, 12, 31), value: 6000),
            .init(date: date(2026, 1, 1), value: 6000),
            .init(date: date(2026, 12, 18, hour: 8), value: 6000),
        ]
        let result = ReportDeepeningPhase10.archiveAnnualCalendar(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.years.map(\.status), [.partial, .partial])
        XCTAssertEqual(result.years.map(\.stepsDays), [2, 1])
        XCTAssertEqual(result.years[0].quarterRecordedDays, [1, 0, 0, 1])
        XCTAssertEqual(result.years[1].quarterRecordedDays, [1, 0, 0, 0])
        XCTAssertTrue(result.summaryLine.contains(
            "上一个完整自然年为部分；本年还没过完不判可归档"))

        let empty = ReportDeepeningPhase10.archiveAnnualCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.years.count, 2)
        XCTAssertEqual(empty.years.map(\.status),
                       Array(repeating: .missing, count: 2))
        XCTAssertTrue(empty.years[1].line.contains(
            "本年完整日里暂无可读取记录"))
        XCTAssertTrue(empty.summaryLine.contains(
            "上一年与本年至今暂无可归档或部分年度"))
        XCTAssertTrue(empty.summaryLine.contains("暂无不等于正常"))
    }
}
