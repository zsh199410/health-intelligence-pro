import XCTest
@testable import HealthCore

final class StressDeepeningPhase5Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核），本周自周一 12 月 14 日起。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func on(_ year: Int, _ month: Int, _ day: Int,
                    _ verdict: RecoveryComposition.Verdict?) -> RecoveryHistory.Day {
        let date = calendar.date(from: DateComponents(year: year, month: month,
                                                      day: day))!
        return RecoveryHistory.Day(date: date, verdict: verdict, judgedCount: 3)
    }

    /// 某月起连续 n 天同一结论。
    private func run(_ year: Int, _ month: Int, _ day: Int, _ count: Int,
                     _ verdict: RecoveryComposition.Verdict?) -> [RecoveryHistory.Day] {
        let start = calendar.date(from: DateComponents(year: year, month: month,
                                                       day: day))!
        return (0..<count).map { offset in
            RecoveryHistory.Day(
                date: calendar.date(byAdding: .day, value: offset, to: start)!,
                verdict: verdict, judgedCount: 3)
        }
    }

    /// 距今天数（0 = 今天，负数 = 未来）→ 逐日结论。
    private func ago(_ daysAgo: Int,
                     _ verdict: RecoveryComposition.Verdict?) -> RecoveryHistory.Day {
        let date = calendar.date(byAdding: .day, value: -daysAgo,
                                 to: calendar.startOfDay(for: now))!
        return RecoveryHistory.Day(date: date, verdict: verdict, judgedCount: 3)
    }

    // MARK: 负荷季节趋势

    func testSeasonalTrendSharesAndComparisons() {
        // 2025冬：偏负荷 10 + 偏轻松 10 → 50%。
        // 2026春：无记录。2026夏：偏负荷 5 + 偏轻松 15 → 25%。
        // 2026秋：偏负荷 16 + 偏轻松 4 → 80%。
        // 本季 2026冬（12-01…12-14）：偏负荷 7 + 偏轻松 7 → 50%。
        var days: [RecoveryHistory.Day] = []
        days += run(2025, 12, 1, 10, .consistentStrain)
        days += run(2025, 12, 11, 10, .consistentEase)
        days += run(2026, 6, 1, 5, .consistentStrain)
        days += run(2026, 6, 6, 15, .consistentEase)
        days += run(2026, 9, 1, 16, .consistentStrain)
        days += run(2026, 9, 17, 4, .consistentEase)
        days += run(2026, 12, 1, 7, .consistentStrain)
        days += run(2026, 12, 8, 7, .consistentEase)
        days.append(on(2026, 12, 25, .consistentStrain)) // 未来不计
        let result = StrainSeasonalTrend.evaluate(days: days, now: now,
                                                  calendar: calendar)
        XCTAssertEqual(result.seasons.map(\.label),
                       ["2025年冬（12–2月）", "2026年春（3–5月）",
                        "2026年夏（6–8月）", "2026年秋（9–11月）",
                        "2026年冬（12–2月）"])
        XCTAssertEqual(result.seasons.map(\.judgedDays), [20, 0, 20, 20, 14])
        XCTAssertEqual(result.seasons[0].strainSharePercent, 50)
        XCTAssertNil(result.seasons[1].strainSharePercent)
        XCTAssertEqual(result.seasons[2].strainSharePercent, 25)
        XCTAssertEqual(result.seasons[3].strainSharePercent, 80)
        XCTAssertEqual(result.seasons[4].strainSharePercent, 50)
        XCTAssertTrue(result.seasons[4].isCurrentSeason)
        XCTAssertEqual(result.futureExcluded, 1)
        // 本季 50% vs 上一季 80%：低约 30 个百分点；vs 去年同季 50%：基本接近。
        XCTAssertTrue(result.line.contains("本季低约 30 个百分点"))
        XCTAssertTrue(result.line.contains("基本接近"))
        XCTAssertTrue(result.line.contains("不证明季节是原因"))
        XCTAssertTrue(result.line.contains("1 天记录时间在未来"))
    }

    func testSeasonalTrendInsufficientJudgedNoComparison() {
        // 本季只有 5 个可判断日（< 14），上一季够数也不对照；
        // 依据不足与无记录不进分母。
        var days = run(2026, 9, 1, 20, .consistentStrain)
        days += run(2026, 12, 1, 5, .consistentEase)
        days += run(2026, 12, 6, 3, .insufficient)
        days.append(on(2026, 12, 9, nil))
        let result = StrainSeasonalTrend.evaluate(days: days, now: now,
                                                  calendar: calendar)
        let current = result.seasons[4]
        XCTAssertEqual(current.judgedDays, 5)
        XCTAssertEqual(current.insufficientDays, 3)
        XCTAssertEqual(current.noRecordDays, 1)
        XCTAssertNil(current.strainSharePercent)
        XCTAssertTrue(result.line.contains("先不对照"))
        XCTAssertTrue(result.line.contains("没有记录不等于当时没有负荷"))
    }

    func testSeasonalTrendEmpty() {
        let result = StrainSeasonalTrend.evaluate(days: [], now: now,
                                                  calendar: calendar)
        XCTAssertEqual(result.seasons.count, 5)
        XCTAssertEqual(result.seasons.map(\.judgedDays), [0, 0, 0, 0, 0])
        XCTAssertTrue(result.line.contains("先不对照"))
    }

    // MARK: 恢复周历

    func testRecoveryCalendarCountsAndStreak() {
        // 本周至今（距今 0…4）：恢复 2（今、昨）、偏负荷 1。
        // 最近整周（距今 5…11）：恢复 3（5、6、7）、偏负荷 2、平常 2。
        // 此前整周（距今 12…18）：恢复 1（12）、偏负荷 6。
        // 其余 6 个完整周无记录。
        var days: [RecoveryHistory.Day] = []
        days += [ago(0, .consistentEase), ago(1, .consistentEase),
                 ago(2, .consistentStrain)]
        days += [ago(5, .consistentEase), ago(6, .consistentEase),
                 ago(7, .consistentEase), ago(8, .consistentStrain),
                 ago(9, .consistentStrain), ago(10, .allTypical),
                 ago(11, .allTypical)]
        days.append(ago(12, .consistentEase))
        days += (13...18).map { ago($0, .consistentStrain) }
        days.append(ago(-1, .consistentEase)) // 未来不计
        let result = RecoveryWeeklyCalendar.evaluate(days: days, now: now,
                                                     calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        let current = result.weeks[8]
        XCTAssertTrue(current.isCurrentWeek)
        XCTAssertEqual(current.elapsedDays, 5)
        XCTAssertEqual(current.easeDays, 2)
        XCTAssertEqual(current.strainDays, 1)
        XCTAssertEqual(current.judgedDays, 3)
        XCTAssertEqual(result.weeks[7].easeDays, 3)
        XCTAssertEqual(result.weeks[7].judgedDays, 7)
        XCTAssertEqual(result.weeks[6].easeDays, 1)
        XCTAssertEqual(result.weeks[6].strainDays, 6)
        // 完整周恢复合计 3 + 1 = 4；一周至少 2 个恢复日的只有最近整周。
        XCTAssertEqual(result.fullWeeksEaseDays, 4)
        XCTAssertEqual(result.fullWeeksWithTwoEaseDays, 1)
        // 距今 5、6、7 三天连续恢复（本周的 0、1 不续算）。
        XCTAssertEqual(result.longestEaseStreak, 3)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.line.contains("最长连续恢复 3 天"))
        XCTAssertTrue(result.line.contains("不与整周比"))
        XCTAssertTrue(result.line.contains("不等于没有恢复"))
    }

    func testRecoveryCalendarStreakBrokenByMissingDay() {
        // 完整周内恢复日被无记录日隔开：距今 5、7 恢复，6 无记录，
        // 最长连续只有 1 天；依据不足同样中断。
        let days = [ago(5, .consistentEase), ago(7, .consistentEase),
                    ago(9, .consistentEase), ago(10, .insufficient),
                    ago(11, .consistentEase)]
        let result = RecoveryWeeklyCalendar.evaluate(days: days, now: now,
                                                     calendar: calendar)
        XCTAssertEqual(result.fullWeeksEaseDays, 4)
        XCTAssertEqual(result.longestEaseStreak, 1)
        XCTAssertTrue(result.line.contains("还没连成 2 天以上"))
    }

    func testRecoveryCalendarEmpty() {
        let result = RecoveryWeeklyCalendar.evaluate(days: [], now: now,
                                                     calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.fullWeeksEaseDays, 0)
        XCTAssertEqual(result.longestEaseStreak, 0)
        XCTAssertTrue(result.line.contains("还没有出现恢复日"))
        XCTAssertTrue(result.line.contains("不是恢复分"))
    }
}
