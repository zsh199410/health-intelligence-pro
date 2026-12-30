import XCTest
@testable import HealthCore

final class ReportDeepeningPhase7Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核；本周自周一 12/14，
    /// 8 个完整周自 10/19，本周完整日 12/14–12/17 共 4 天）。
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

    // MARK: 完整度周历

    func testCompletenessWeeklyCalendar() {
        // 此前 4 周（10/19、10/26、11/2、11/9）四类各 3 天（约 43%）；
        // 最近 4 周（11/16–12/13）四类全满（100%）；
        // 本周完整日 4 天四类各 2 天（50%）。
        func allCategories(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 10, 19), days: 3, value: value)
                + series(from: date(2026, 10, 26), days: 3, value: value)
                + series(from: date(2026, 11, 2), days: 3, value: value)
                + series(from: date(2026, 11, 9), days: 3, value: value)
                + series(from: date(2026, 11, 16), days: 28, value: value)
                + series(from: date(2026, 12, 14), days: 2, value: value)
        }
        var steps = allCategories(8000)
        steps.append(.init(date: date(2026, 12, 18, hour: 8), value: 8000)) // 今天不计
        steps.append(.init(date: date(2026, 12, 19), value: 8000)) // 未来
        let result = ReportDeepeningPhase7.completenessWeeklyCalendar(
            .init(sleepHours: allCategories(7.5), steps: steps,
                  restingHeartRate: allCategories(60),
                  hrvSDNN: allCategories(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.completeDayCount),
                       [7, 7, 7, 7, 7, 7, 7, 7, 4])
        XCTAssertEqual(result.weeks.map(\.coveragePercent),
                       [43, 43, 43, 43, 100, 100, 100, 100, 50])
        XCTAssertEqual(result.weeks.map(\.recordedDays),
                       [3, 3, 3, 3, 7, 7, 7, 7, 2])
        XCTAssertEqual(result.weeks.first?.label, "10月19日那周")
        XCTAssertEqual(result.weeks.last?.label, "本周（12月14日起）")
        XCTAssertTrue(result.weeks.last?.isCurrentWeek == true)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.weeks[8].line.contains(
            "本周（12月14日起）：覆盖完整度 50%（4 个完整日里 2 天"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近 4 个完整周覆盖完整度 100%，比此前 4 周（43%）高约 57 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康变好或变差"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
        XCTAssertTrue(result.note.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不能与整周直接比"))
        XCTAssertTrue(result.note.contains("覆盖低不等于不正常"))
    }

    func testCompletenessWeeklyCloseAndEmpty() {
        // 8 个完整周四类各 3 天/周（约 43%），近 4 与此前 4 基本接近。
        func close(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            [date(2026, 10, 19), date(2026, 10, 26), date(2026, 11, 2),
             date(2026, 11, 9), date(2026, 11, 16), date(2026, 11, 23),
             date(2026, 11, 30), date(2026, 12, 7)]
                .flatMap { series(from: $0, days: 3, value: value) }
        }
        let result = ReportDeepeningPhase7.completenessWeeklyCalendar(
            .init(sleepHours: close(7.5), steps: close(8000),
                  restingHeartRate: close(60), hrvSDNN: close(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.coveragePercent),
                       [43, 43, 43, 43, 43, 43, 43, 43, 0])
        XCTAssertTrue(result.weeks[8].line.contains("暂无可读取记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近 4 个完整周覆盖完整度 43%，与此前 4 周（43%）基本接近"))

        let empty = ReportDeepeningPhase7.completenessWeeklyCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.weeks.map(\.coveragePercent),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains("最近 8 个完整周暂无可读取记录"))
        XCTAssertTrue(empty.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 归档周历

    func testArchiveWeeklyCalendar() {
        // 最近 4 周（11/16–12/13）四类全满，逐周可归档；
        // 此前 4 周仅首周步数 2 天部分、其余暂无；
        // 本周睡眠 2 天 + 把脉 1 次，只判部分、不判可归档。
        func ready(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 11, 16), days: 28, value: value)
        }
        var steps = ready(8000)
        steps += series(from: date(2026, 10, 19), days: 2, value: 6000)
        var sleep = ready(7.5)
        sleep += series(from: date(2026, 12, 14), days: 2, value: 7.5)
        let result = ReportDeepeningPhase7.archiveWeeklyCalendar(
            .init(sleepHours: sleep, steps: steps,
                  restingHeartRate: ready(60), hrvSDNN: ready(45),
                  pulseSessions: [.init(date: date(2026, 12, 15))]),
            now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.status),
                       [.partial, .missing, .missing, .missing,
                        .ready, .ready, .ready, .ready, .partial])
        XCTAssertEqual(result.weeks[4].sleepDays, 7)
        XCTAssertEqual(result.weeks[8].sleepDays, 2)
        XCTAssertEqual(result.weeks[8].pulseCount, 1)
        XCTAssertTrue(result.weeks[4].line.contains(
            "11月16日那周：可归档 · 睡眠 7 天、步数 7 天"))
        XCTAssertTrue(result.weeks[4].line.contains("四类日指标 4 类满 4 天"))
        XCTAssertTrue(result.weeks[1].line.contains("暂无可读取记录"))
        XCTAssertTrue(result.weeks[8].line.contains(
            "本周（12月14日起）：部分 · 睡眠 2 天"))
        XCTAssertTrue(result.weeks[8].line.contains("算到昨日完整日，周末再归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近 4 个完整周里 4 个可归档，比此前 4 周多 4 个"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("本周未过完不判可归档"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("把脉次数只展示、不作归档门槛"))
    }

    func testArchiveWeeklyCalendarEmpty() {
        let result = ReportDeepeningPhase7.archiveWeeklyCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.status),
                       Array(repeating: .missing, count: 9))
        XCTAssertTrue(result.weeks[8].line.contains("本周完整日里暂无可读取记录"))
        XCTAssertTrue(result.summaryLine.contains("最近 8 个完整周暂无可归档或部分周"))
        XCTAssertTrue(result.summaryLine.contains("暂无不等于正常"))
    }
}
