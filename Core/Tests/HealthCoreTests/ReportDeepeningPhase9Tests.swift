import XCTest
@testable import HealthCore

final class ReportDeepeningPhase9Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核；3 个完整季度为
    /// 2026 年第 1–3 季度，本季完整日 10/1–12/17 共 78 天）。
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

    // MARK: 完整度季度

    func testCompletenessQuarterlyCalendar() {
        // 第 1 季度四类各 45 天（45/90=50%），第 2 季度各 45 天
        // （45/91≈49%），第 3 季度四类全满（100%）；
        // 本季完整日 78 天四类各 39 天（50%）。
        func allCategories(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 1, 1), days: 45, value: value)
                + series(from: date(2026, 4, 1), days: 45, value: value)
                + series(from: date(2026, 7, 1), days: 92, value: value)
                + series(from: date(2026, 10, 1), days: 39, value: value)
        }
        var steps = allCategories(8000)
        steps.append(.init(date: date(2026, 12, 18, hour: 8), value: 8000)) // 今天不计
        steps.append(.init(date: date(2026, 12, 19), value: 8000)) // 未来
        let result = ReportDeepeningPhase9.completenessQuarterlyCalendar(
            .init(sleepHours: allCategories(7.5), steps: steps,
                  restingHeartRate: allCategories(60),
                  hrvSDNN: allCategories(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.count, 4)
        XCTAssertEqual(result.quarters.map(\.completeDayCount),
                       [90, 91, 92, 78])
        XCTAssertEqual(result.quarters.map(\.coveragePercent),
                       [50, 49, 100, 50])
        XCTAssertEqual(result.quarters.map(\.recordedDays),
                       [45, 45, 92, 39])
        XCTAssertEqual(result.quarters[0].monthPercents, [100, 50, 0])
        XCTAssertEqual(result.quarters[3].monthPercents, [100, 27, 0])
        XCTAssertEqual(result.quarters.first?.label, "2026年第1季度")
        XCTAssertEqual(result.quarters.last?.label, "本季至今（2026年第4季度）")
        XCTAssertTrue(result.quarters.last?.isCurrentQuarter == true)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.quarters[3].line.contains(
            "本季至今（2026年第4季度）：覆盖完整度 50%（78 个完整日里 39 天"))
        XCTAssertTrue(result.quarters[3].line.contains(
            "季内首月 100%、次月 27%、末月 0%"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近一个完整季度覆盖完整度 100%，比上一个完整季度（49%）高约 51 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康变好或变差"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
        XCTAssertTrue(result.note.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不能与整季直接比"))
        XCTAssertTrue(result.note.contains("覆盖低不等于不正常"))
    }

    func testCompletenessQuarterlyCloseAndEmpty() {
        // 第 1/2/3 季度四类各 45/45/46 天，占比 50%/49%/50%，
        // 最近季与上季差 1 个百分点，基本接近。
        func close(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 1, 1), days: 45, value: value)
                + series(from: date(2026, 4, 1), days: 45, value: value)
                + series(from: date(2026, 7, 1), days: 46, value: value)
        }
        let result = ReportDeepeningPhase9.completenessQuarterlyCalendar(
            .init(sleepHours: close(7.5), steps: close(8000),
                  restingHeartRate: close(60), hrvSDNN: close(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.coveragePercent),
                       [50, 49, 50, 0])
        XCTAssertTrue(result.quarters[3].line.contains("暂无可读取记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近一个完整季度覆盖完整度 50%，与上一个完整季度（49%）基本接近"))

        let empty = ReportDeepeningPhase9.completenessQuarterlyCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.quarters.map(\.coveragePercent), [0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains("最近 3 个完整季度暂无可读取记录"))
        XCTAssertTrue(empty.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 归档季度

    func testArchiveQuarterlyCalendar() {
        // 第 3 季度四类全满，逐类满 42 天可归档；
        // 第 1 季度仅步数 2 天部分、第 2 季度暂无；
        // 本季睡眠 2 天 + 把脉 1 次，只判部分、不判可归档。
        func ready(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 7, 1), days: 92, value: value)
        }
        var steps = ready(8000)
        steps += series(from: date(2026, 1, 1), days: 2, value: 6000)
        var sleep = ready(7.5)
        sleep += series(from: date(2026, 10, 1), days: 2, value: 7.5)
        let result = ReportDeepeningPhase9.archiveQuarterlyCalendar(
            .init(sleepHours: sleep, steps: steps,
                  restingHeartRate: ready(60), hrvSDNN: ready(45),
                  pulseSessions: [.init(date: date(2026, 11, 15))]),
            now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.count, 4)
        XCTAssertEqual(result.quarters.map(\.status),
                       [.partial, .missing, .ready, .partial])
        XCTAssertEqual(result.quarters[2].sleepDays, 92)
        XCTAssertEqual(result.quarters[2].monthRecordedDays, [31, 31, 30])
        XCTAssertEqual(result.quarters[3].sleepDays, 2)
        XCTAssertEqual(result.quarters[3].pulseCount, 1)
        XCTAssertTrue(result.quarters[2].line.contains(
            "2026年第3季度：可归档 · 睡眠 92 天、步数 92 天"))
        XCTAssertTrue(result.quarters[2].line.contains("四类日指标 4 类满 42 天"))
        XCTAssertTrue(result.quarters[2].line.contains(
            "季内三月至少一类有记录 31/31/30 天"))
        XCTAssertTrue(result.quarters[1].line.contains("暂无可读取记录"))
        XCTAssertTrue(result.quarters[3].line.contains(
            "本季至今（2026年第4季度）：部分 · 睡眠 2 天"))
        XCTAssertTrue(result.quarters[3].line.contains("算到昨日完整日，季末再归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "最近 3 个完整季度里 1 个可归档，最近一个完整季度为可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("本季未过完不判可归档"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("把脉次数只展示、不作归档门槛"))
    }

    func testArchiveQuarterlyCalendarEmpty() {
        let result = ReportDeepeningPhase9.archiveQuarterlyCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.count, 4)
        XCTAssertEqual(result.quarters.map(\.status),
                       Array(repeating: .missing, count: 4))
        XCTAssertTrue(result.quarters[3].line.contains("本季完整日里暂无可读取记录"))
        XCTAssertTrue(result.summaryLine.contains("最近 3 个完整季度暂无可归档或部分季度"))
        XCTAssertTrue(result.summaryLine.contains("暂无不等于正常"))
    }
}
