import XCTest
@testable import HealthCore

final class StressDeepeningPhase7Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核）；本周自周一 12-14 起，
    /// 8 个完整周自周一 2026-10-19 起。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func day(_ date: Date,
                     _ verdict: RecoveryComposition.Verdict?) -> RecoveryHistory.Day {
        RecoveryHistory.Day(date: date, verdict: verdict, judgedCount: 3)
    }

    /// 某周一开始的一整周：工作日前 weekdayStrain 天偏负荷、其余
    /// 偏轻松；周末前 weekendStrain 天偏负荷、其余偏轻松。
    private func week(starting year: Int, _ month: Int, _ dayOfMonth: Int,
                      weekdayStrain: Int, weekendStrain: Int)
        -> [RecoveryHistory.Day] {
        let start = calendar.date(from: DateComponents(
            year: year, month: month, day: dayOfMonth))!
        return (0..<7).map { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: start)!
            let strain = offset < 5 ? offset < weekdayStrain
                : offset - 5 < weekendStrain
            return day(date, strain ? .consistentStrain : .consistentEase)
        }
    }

    private func on(_ year: Int, _ month: Int, _ dayOfMonth: Int,
                    _ verdict: RecoveryComposition.Verdict?)
        -> RecoveryHistory.Day {
        day(calendar.date(from: DateComponents(
            year: year, month: month, day: dayOfMonth))!, verdict)
    }

    // MARK: 负荷周历（工作日 / 周末拆分）

    func testWeekdayWeekendSharesAndComparison() {
        // 此前 4 周（10-19/10-26/11-02/11-09）：工作日偏负荷
        // 1/5、周末 1/2 → 工作日 20%、周末 50%。
        // 最近 4 周（11-16/11-23/11-30/12-07）：工作日 4/5、
        // 周末 0/2 → 工作日 80%、周末 0%。
        var days: [RecoveryHistory.Day] = []
        for start in [(10, 19), (10, 26), (11, 2), (11, 9)] {
            days += week(starting: 2026, start.0, start.1,
                         weekdayStrain: 1, weekendStrain: 1)
        }
        for start in [(11, 16), (11, 23), (11, 30), (12, 7)] {
            days += week(starting: 2026, start.0, start.1,
                         weekdayStrain: 4, weekendStrain: 0)
        }
        // 本周至今周一至周五：偏负荷 2 天、偏轻松 3 天。
        days += [on(2026, 12, 14, .consistentStrain),
                 on(2026, 12, 15, .consistentStrain),
                 on(2026, 12, 16, .consistentEase),
                 on(2026, 12, 17, .consistentEase),
                 on(2026, 12, 18, .consistentEase),
                 on(2026, 12, 25, .consistentStrain)] // 未来不计
        let result = StrainWeekdayWeekendCalendar.evaluate(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.weekdayStrainDays),
                       [1, 1, 1, 1, 4, 4, 4, 4, 2])
        XCTAssertEqual(result.weeks.map(\.weekendStrainDays),
                       [1, 1, 1, 1, 0, 0, 0, 0, 0])
        XCTAssertEqual(result.weeks.map(\.judgedDays),
                       [7, 7, 7, 7, 7, 7, 7, 7, 5])
        XCTAssertEqual(result.weeks.last?.elapsedDays, 5)
        XCTAssertEqual(result.priorWeekdaySharePercent, 20)
        XCTAssertEqual(result.recentWeekdaySharePercent, 80)
        XCTAssertEqual(result.priorWeekendSharePercent, 50)
        XCTAssertEqual(result.recentWeekendSharePercent, 0)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.line.contains("工作日偏负荷约占 80%"))
        XCTAssertTrue(result.line.contains("最近 4 周高约 60 个百分点"))
        XCTAssertTrue(result.line.contains("最近 4 周低约 50 个百分点"))
        XCTAssertTrue(result.line.contains("不证明工作或休息是原因"))
        XCTAssertTrue(result.line.contains("1 天记录时间在未来"))
    }

    func testWeekdayWeekendInsufficientAndEmpty() {
        // 只有本周两天：完整周可判断不足，不给占比、不对照。
        let sparse = StrainWeekdayWeekendCalendar.evaluate(
            days: [on(2026, 12, 14, .consistentStrain),
                   on(2026, 12, 15, .insufficient)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.weeks.last?.strainDays, 1)
        XCTAssertEqual(sparse.weeks.last?.judgedDays, 1)
        XCTAssertNil(sparse.recentWeekdaySharePercent)
        XCTAssertNil(sparse.recentWeekendSharePercent)
        XCTAssertTrue(sparse.line.contains("先不对照"))
        XCTAssertTrue(sparse.line.contains("没有记录不等于没有负荷"))

        let empty = StrainWeekdayWeekendCalendar.evaluate(
            days: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.weeks.map(\.judgedDays),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(empty.line.contains("不是压力分"))
    }

    // MARK: 恢复周历（恢复间隔）

    func testRecoveryGapZeroWeeksAndLongestStretch() {
        // 10-19 周：仅周一恢复；10-26/11-02/11-09 三周无恢复日；
        // 11-16 周周日（11-22）恢复；11-23/11-30/12-07 周周一恢复。
        // 最长无恢复段 10-20…11-21 共 33 天。
        var days: [RecoveryHistory.Day] = []
        for start in [(10, 19), (10, 26), (11, 2), (11, 9),
                      (11, 16), (11, 23), (11, 30), (12, 7)] {
            days += week(starting: 2026, start.0, start.1,
                         weekdayStrain: 5, weekendStrain: 2)
        }
        func ease(_ month: Int, _ dayOfMonth: Int) {
            days.removeAll {
                calendar.isDate($0.date, inSameDayAs: calendar.date(
                    from: DateComponents(year: 2026, month: month,
                                         day: dayOfMonth))!)
            }
            days.append(on(2026, month, dayOfMonth, .consistentEase))
        }
        ease(10, 19); ease(11, 22); ease(11, 23); ease(11, 30); ease(12, 7)
        days += [on(2026, 12, 16, .consistentEase),
                 on(2026, 12, 25, .consistentEase)] // 未来不计
        let result = RecoveryGapWeeklyCalendar.evaluate(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.easeDays),
                       [1, 0, 0, 0, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.priorZeroEaseWeeks, 3)
        XCTAssertEqual(result.recentZeroEaseWeeks, 0)
        XCTAssertEqual(result.longestNoEaseStretchDays, 33)
        XCTAssertEqual(result.latestEaseAgeDays, 2)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.line.contains("最近 4 个完整周里 0 周没有恢复日"))
        XCTAssertTrue(result.line.contains("最长一段 33 天没有恢复日"))
        XCTAssertTrue(result.line.contains("最近一个恢复日是 2 天前"))
        XCTAssertTrue(result.line.contains("不等于没有恢复"))
    }

    func testRecoveryGapEmptyAndToday() {
        let empty = RecoveryGapWeeklyCalendar.evaluate(
            days: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.weeks.map(\.easeDays),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(empty.priorZeroEaseWeeks, 4)
        XCTAssertEqual(empty.recentZeroEaseWeeks, 4)
        XCTAssertEqual(empty.longestNoEaseStretchDays, 56)
        XCTAssertNil(empty.latestEaseAgeDays)
        XCTAssertTrue(empty.line.contains("还没有出现恢复日"))
        XCTAssertTrue(empty.line.contains("不是恢复分"))

        let today = RecoveryGapWeeklyCalendar.evaluate(
            days: [on(2026, 12, 18, .consistentEase)],
            now: now, calendar: calendar)
        XCTAssertEqual(today.latestEaseAgeDays, 0)
        XCTAssertTrue(today.line.contains("最近一个恢复日是今天"))
    }
}
