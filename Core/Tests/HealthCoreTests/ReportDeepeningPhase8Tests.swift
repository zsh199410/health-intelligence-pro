import XCTest
@testable import HealthCore

final class ReportDeepeningPhase8Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核；6 个完整月为 6–11 月，
    /// 本月完整日 12/1–12/17 共 17 天）。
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

    // MARK: 完整度月历

    func testCompletenessMonthlyCalendar() {
        // 此前 3 个月（6/7/8 月）四类各 15 天（50%/48%/48%）；
        // 最近 3 个月（9/10/11 月）四类全满（100%）；
        // 本月完整日 17 天四类各 8 天（约 47%，全在上半月）。
        func allCategories(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 6, 1), days: 15, value: value)
                + series(from: date(2026, 7, 1), days: 15, value: value)
                + series(from: date(2026, 8, 1), days: 15, value: value)
                + series(from: date(2026, 9, 1), days: 91, value: value)
                + series(from: date(2026, 12, 1), days: 8, value: value)
        }
        var steps = allCategories(8000)
        steps.append(.init(date: date(2026, 12, 18, hour: 8), value: 8000)) // 今天不计
        steps.append(.init(date: date(2026, 12, 19), value: 8000)) // 未来
        let result = ReportDeepeningPhase8.completenessMonthlyCalendar(
            .init(sleepHours: allCategories(7.5), steps: steps,
                  restingHeartRate: allCategories(60),
                  hrvSDNN: allCategories(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 7)
        XCTAssertEqual(result.months.map(\.completeDayCount),
                       [30, 31, 31, 30, 31, 30, 17])
        XCTAssertEqual(result.months.map(\.coveragePercent),
                       [50, 48, 48, 100, 100, 100, 47])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [15, 15, 15, 30, 31, 30, 8])
        XCTAssertEqual(result.months[0].firstHalfPercent, 100)
        XCTAssertEqual(result.months[0].secondHalfPercent, 0)
        XCTAssertEqual(result.months[6].firstHalfPercent, 53)
        XCTAssertEqual(result.months[6].secondHalfPercent, 0)
        XCTAssertEqual(result.months.first?.label, "2026年6月")
        XCTAssertEqual(result.months.last?.label, "本月至今（2026年12月）")
        XCTAssertTrue(result.months.last?.isCurrentMonth == true)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months[6].line.contains(
            "本月至今（2026年12月）：覆盖完整度 47%（17 个完整日里 8 天"))
        XCTAssertTrue(result.months[6].line.contains("上半月 53%、下半月 0%"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近 3 个完整月覆盖完整度 100%，比此前 3 个月（49%）高约 51 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康变好或变差"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
        XCTAssertTrue(result.note.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不能与整月直接比"))
        XCTAssertTrue(result.note.contains("覆盖低不等于不正常"))
    }

    func testCompletenessMonthlyCloseAndEmpty() {
        // 6 个完整月四类各 15 天/月，近 3 与此前 3 合并占比均约 49%。
        func close(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            [date(2026, 6, 1), date(2026, 7, 1), date(2026, 8, 1),
             date(2026, 9, 1), date(2026, 10, 1), date(2026, 11, 1)]
                .flatMap { series(from: $0, days: 15, value: value) }
        }
        let result = ReportDeepeningPhase8.completenessMonthlyCalendar(
            .init(sleepHours: close(7.5), steps: close(8000),
                  restingHeartRate: close(60), hrvSDNN: close(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.coveragePercent),
                       [50, 48, 48, 50, 48, 50, 0])
        XCTAssertTrue(result.months[6].line.contains("暂无可读取记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近 3 个完整月覆盖完整度 49%，与此前 3 个月（49%）基本接近"))

        let empty = ReportDeepeningPhase8.completenessMonthlyCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.months.map(\.coveragePercent),
                       [0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains("最近 6 个完整月暂无可读取记录"))
        XCTAssertTrue(empty.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 归档月历

    func testArchiveMonthlyCalendar() {
        // 最近 3 个月（9/10/11 月）四类全满，逐月可归档；
        // 此前 3 个月仅 6 月步数 2 天部分、7/8 月暂无；
        // 本月睡眠 2 天 + 把脉 1 次，只判部分、不判可归档。
        func ready(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 9, 1), days: 91, value: value)
        }
        var steps = ready(8000)
        steps += series(from: date(2026, 6, 1), days: 2, value: 6000)
        var sleep = ready(7.5)
        sleep += series(from: date(2026, 12, 1), days: 2, value: 7.5)
        let result = ReportDeepeningPhase8.archiveMonthlyCalendar(
            .init(sleepHours: sleep, steps: steps,
                  restingHeartRate: ready(60), hrvSDNN: ready(45),
                  pulseSessions: [.init(date: date(2026, 12, 15))]),
            now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 7)
        XCTAssertEqual(result.months.map(\.status),
                       [.partial, .missing, .missing,
                        .ready, .ready, .ready, .partial])
        XCTAssertEqual(result.months[3].sleepDays, 30)
        XCTAssertEqual(result.months[5].sleepDays, 30)
        XCTAssertEqual(result.months[6].sleepDays, 2)
        XCTAssertEqual(result.months[6].pulseCount, 1)
        XCTAssertTrue(result.months[3].line.contains(
            "2026年9月：可归档 · 睡眠 30 天、步数 30 天"))
        XCTAssertTrue(result.months[3].line.contains("四类日指标 4 类满 14 天"))
        XCTAssertTrue(result.months[1].line.contains("暂无可读取记录"))
        XCTAssertTrue(result.months[6].line.contains(
            "本月至今（2026年12月）：部分 · 睡眠 2 天"))
        XCTAssertTrue(result.months[6].line.contains("算到昨日完整日，月末再归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近 3 个完整月里 3 个可归档，比此前 3 个月多 3 个"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("本月未过完不判可归档"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("把脉次数只展示、不作归档门槛"))
    }

    func testArchiveMonthlyCalendarEmpty() {
        let result = ReportDeepeningPhase8.archiveMonthlyCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 7)
        XCTAssertEqual(result.months.map(\.status),
                       Array(repeating: .missing, count: 7))
        XCTAssertTrue(result.months[6].line.contains("本月完整日里暂无可读取记录"))
        XCTAssertTrue(result.summaryLine.contains("最近 6 个完整月暂无可归档或部分月"))
        XCTAssertTrue(result.summaryLine.contains("暂无不等于正常"))
    }
}
