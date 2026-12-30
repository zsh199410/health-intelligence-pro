import XCTest
@testable import HealthCore

final class StressDeepeningPhase4Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核），本周自周一 12 月 14 日起。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    /// 距今天数（0 = 今天，负数 = 未来）→ 逐日结论。
    private func day(_ daysAgo: Int,
                     _ verdict: RecoveryComposition.Verdict?) -> RecoveryHistory.Day {
        let date = calendar.date(byAdding: .day, value: -daysAgo,
                                 to: calendar.startOfDay(for: now))!
        return RecoveryHistory.Day(date: date, verdict: verdict, judgedCount: 3)
    }

    /// 连续区间逐日同一结论（daysAgo 含两端）。
    private func span(_ from: Int, _ to: Int,
                      _ verdict: RecoveryComposition.Verdict?) -> [RecoveryHistory.Day] {
        (from...to).map { day($0, verdict) }
    }

    // MARK: 负荷周历

    func testWeeklyCalendarCountsAndDelta() {
        // 本周至今（12-14…12-18）：偏负荷 2、偏轻松 1、平常 1、不一致 1。
        // 最近整周（12-07…12-13）：偏负荷 3、偏轻松 2、平常 1、依据不足 1。
        // 此前整周（11-30…12-06）：偏负荷 1、其余平常 6。
        var days: [RecoveryHistory.Day] = []
        days += [day(4, .consistentStrain), day(3, .consistentStrain),
                 day(2, .consistentEase), day(1, .allTypical), day(0, .mixed)]
        days += [day(11, .consistentStrain), day(10, .consistentStrain),
                 day(9, .consistentStrain), day(8, .consistentEase),
                 day(7, .consistentEase), day(6, .allTypical),
                 day(5, .insufficient)]
        days += [day(18, .consistentStrain)] + span(12, 17, .allTypical)
        let result = StrainWeeklyCalendar.evaluate(days: days, now: now,
                                                   calendar: calendar)
        XCTAssertEqual(result.weeks.count, 8)
        let current = result.weeks[7]
        XCTAssertTrue(current.isCurrentWeek)
        XCTAssertEqual(current.elapsedDays, 5)
        XCTAssertEqual(current.strainDays, 2)
        XCTAssertEqual(current.easeDays, 1)
        XCTAssertEqual(current.judgedDays, 5)
        let latestFull = result.weeks[6]
        XCTAssertEqual(latestFull.elapsedDays, 7)
        XCTAssertEqual(latestFull.strainDays, 3)
        XCTAssertEqual(latestFull.judgedDays, 6)
        XCTAssertEqual(latestFull.insufficientDays, 1)
        // 3 - 1 = 多 2 天偏负荷。
        XCTAssertEqual(result.latestFullWeekStrainDelta, 2)
        XCTAssertTrue(result.line.contains("本周还没过完，不与整周比"))
        XCTAssertTrue(result.line.contains("比此前一个整周多 2 天偏负荷"))
        XCTAssertTrue(result.line.contains("不当作轻松日"))
    }

    func testWeeklyCalendarInsufficientJudgedNoDelta() {
        // 最近整周只有 2 个可判断日（< 3），不做周对照；其余无记录。
        let days = [day(11, .consistentStrain), day(10, .consistentEase)]
            + span(12, 18, .allTypical)
        let result = StrainWeeklyCalendar.evaluate(days: days, now: now,
                                                   calendar: calendar)
        XCTAssertNil(result.latestFullWeekStrainDelta)
        XCTAssertEqual(result.weeks[6].noRecordDays, 5)
        XCTAssertTrue(result.line.contains("先不做周与周的对照"))
    }

    func testWeeklyCalendarEmptyAndFutureExcluded() {
        // 未来偏负荷不计；全无记录时本周可判断 0 天。
        let result = StrainWeeklyCalendar.evaluate(
            days: [day(-2, .consistentStrain)], now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 8)
        XCTAssertEqual(result.weeks[7].strainDays, 0)
        XCTAssertEqual(result.weeks[7].judgedDays, 0)
        XCTAssertEqual(result.weeks[7].noRecordDays, 5)
        XCTAssertNil(result.latestFullWeekStrainDelta)
    }

    // MARK: 轻松日占比趋势

    func testEaseShareTrendIncrease() {
        // 近 4 完整周（11-16…12-13，距今 5…32 天）：偏轻松 14、平常 14 → 50%。
        // 此前 4 完整周（10-19…11-15，距今 33…60 天）：偏轻松 7、平常 21 → 25%。
        var days: [RecoveryHistory.Day] = []
        for ago in 5...32 {
            days.append(day(ago, ago % 2 == 0 ? .consistentEase : .allTypical))
        }
        for ago in 33...60 {
            days.append(day(ago, ago % 4 == 0 ? .consistentEase : .allTypical))
        }
        // 本周偏轻松不进趋势。
        days.append(day(0, .consistentEase))
        let result = EaseShareTrend.evaluate(days: days, now: now, calendar: calendar)
        XCTAssertEqual(result.recentEaseDays, 14)
        XCTAssertEqual(result.recentJudgedDays, 28)
        XCTAssertEqual(result.priorEaseDays, 7)
        XCTAssertEqual(result.priorJudgedDays, 28)
        XCTAssertEqual(result.recentSharePercent, 50)
        XCTAssertEqual(result.priorSharePercent, 25)
        XCTAssertEqual(result.shareDeltaPoints, 25)
        XCTAssertTrue(result.line.contains("轻松日占比多了约 25 个百分点"))
        XCTAssertTrue(result.line.contains("不等于身体好坏"))
    }

    func testEaseShareTrendCloseShares() {
        // 近段 13/28 ≈ 46%，前段 14/28 = 50%，差约 -4 个百分点，基本接近。
        var days: [RecoveryHistory.Day] = []
        for ago in 5...32 {
            days.append(day(ago, ago <= 17 ? .consistentEase : .allTypical))
        }
        for ago in 33...60 {
            days.append(day(ago, ago % 2 == 0 ? .consistentEase : .allTypical))
        }
        let result = EaseShareTrend.evaluate(days: days, now: now, calendar: calendar)
        XCTAssertEqual(result.recentEaseDays, 13)
        XCTAssertEqual(result.priorEaseDays, 14)
        XCTAssertTrue(result.line.contains("基本接近"))
    }

    func testEaseShareTrendInsufficientJudged() {
        // 近段只有 4 个可判断日（< 7），不给占比；依据不足不进分母。
        var days = span(5, 8, .consistentEase) + span(9, 32, .insufficient)
        days += span(33, 60, .allTypical)
        let result = EaseShareTrend.evaluate(days: days, now: now, calendar: calendar)
        XCTAssertEqual(result.recentJudgedDays, 4)
        XCTAssertNil(result.recentSharePercent)
        XCTAssertNil(result.shareDeltaPoints)
        XCTAssertTrue(result.line.contains("先不下结论"))
        XCTAssertTrue(result.line.contains("没记录不等于没有负荷"))
    }

    func testEaseShareTrendEmpty() {
        let result = EaseShareTrend.evaluate(days: [], now: now, calendar: calendar)
        XCTAssertEqual(result.recentJudgedDays, 0)
        XCTAssertEqual(result.priorJudgedDays, 0)
        XCTAssertNil(result.shareDeltaPoints)
        XCTAssertTrue(result.line.contains("本周未过完不进这组对照"))
    }
}
