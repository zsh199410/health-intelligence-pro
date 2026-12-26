import XCTest
@testable import HealthCore

final class StressDeepeningPhase8Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核）；6 个完整月为
    /// 2026 年 6–11 月，本月至今 18 天。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func on(_ year: Int, _ month: Int, _ dayOfMonth: Int,
                    _ verdict: RecoveryComposition.Verdict?)
        -> RecoveryHistory.Day {
        RecoveryHistory.Day(
            date: calendar.date(from: DateComponents(
                year: year, month: month, day: dayOfMonth))!,
            verdict: verdict, judgedCount: 3)
    }

    /// 整月逐日：前 strainDays 天偏负荷，其余天偏轻松。
    private func month(_ month: Int, strainDays: Int,
                       totalDays: Int) -> [RecoveryHistory.Day] {
        (1...totalDays).map {
            on(2026, month, $0,
               $0 <= strainDays ? .consistentStrain : .consistentEase)
        }
    }

    /// 6–8 月每月前 15 天偏负荷、其余恢复；9 月整月偏负荷；
    /// 10 月整月偏负荷；11 月前 25 天偏负荷、后 5 天恢复；
    /// 12 月 1–17 日偏负荷、18 日恢复。另加窗口外与未来各 1 天。
    private func fullDataset() -> [RecoveryHistory.Day] {
        var days: [RecoveryHistory.Day] = []
        days += month(6, strainDays: 15, totalDays: 30)
        days += month(7, strainDays: 15, totalDays: 31)
        days += month(8, strainDays: 15, totalDays: 31)
        days += month(9, strainDays: 30, totalDays: 30)
        days += month(10, strainDays: 31, totalDays: 31)
        days += month(11, strainDays: 25, totalDays: 30)
        days += month(12, strainDays: 17, totalDays: 18)
        days += [on(2026, 5, 31, .consistentStrain),
                 on(2026, 12, 25, .consistentEase)]
        return days
    }

    func testStrainMonthlySharesAndComparison() {
        let result = StressDeepeningPhase8.strainMonthlyCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 7)
        XCTAssertEqual(result.months.map(\.strainDays),
                       [15, 15, 15, 30, 31, 25, 17])
        XCTAssertEqual(result.months.map(\.judgedDays),
                       [30, 31, 31, 30, 31, 30, 18])
        XCTAssertEqual(result.months.map(\.elapsedDays),
                       [30, 31, 31, 30, 31, 30, 18])
        XCTAssertEqual(result.months.last?.label, "本月至今（2026年12月）")
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        let text = result.textLines.joined(separator: "\n")
        // 此前 3 月 45/92≈49%，近 3 月 86/91≈95%，高约 46 个百分点。
        XCTAssertTrue(text.contains(
            "近 3 个完整月偏负荷约占 95%，此前 3 个月约占 49%，"
            + "最近 3 个月高约 46 个百分点。"))
        XCTAssertTrue(text.contains("本月还没过完，单独列出不与整月比"))
        XCTAssertTrue(text.contains("没有记录不等于没有负荷"))
    }

    func testRecoveryMonthlyZeroEaseStretchAndLatest() {
        let result = StressDeepeningPhase8.recoveryMonthlyCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.easeDays),
                       [15, 16, 16, 0, 0, 5, 1])
        XCTAssertEqual(result.recentZeroEaseMonths, 2)
        XCTAssertEqual(result.priorZeroEaseMonths, 0)
        // 9 月 1 日至 11 月 25 日连续没有恢复日：30+31+25=86 天。
        XCTAssertEqual(result.longestNoEaseStretchDays, 86)
        XCTAssertEqual(result.latestEaseAgeDays, 0)
        let text = result.textLines.joined(separator: "\n")
        // 此前 3 月恢复 47/92≈51%，近 3 月 5/91≈5%，低约 46 个百分点。
        XCTAssertTrue(text.contains(
            "近 3 个完整月恢复日约占 5%，此前 3 个月约占 51%，"
            + "最近 3 个月低约 46 个百分点。"))
        XCTAssertTrue(text.contains(
            "最近 3 个完整月里 2 个月没有恢复日，此前 3 个月 0 个月"))
        XCTAssertTrue(text.contains("最长一段 86 天没有恢复日"))
        XCTAssertTrue(text.contains("最近一个恢复日是今天。"))
        // 满数据时尾句口径为「没有记录或依据不足…也不等于没有恢复」；
        // 「没有记录不等于没有恢复」只在空态/整月无可判断记录时出现。
        XCTAssertTrue(text.contains("也不等于没有恢复"))
    }

    func testMonthBoundaryInsufficientAndEmpty() {
        // 5 月 31 日窗口外、6 月 1 日首月、11 月 30 日末完整月、
        // 12 月 1 日本月；可判断天数不足 30 不对照。
        let days = [on(2026, 5, 31, .consistentStrain),
                    on(2026, 6, 1, .consistentStrain),
                    on(2026, 11, 30, .consistentEase),
                    on(2026, 12, 1, .consistentEase)]
        let strain = StressDeepeningPhase8.strainMonthlyCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.months.map(\.strainDays),
                       [1, 0, 0, 0, 0, 0, 0])
        // 6/1 偏负荷、11/30 恢复、12/1 恢复均可判断。
        XCTAssertEqual(strain.months.map(\.judgedDays),
                       [1, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(strain.outsideWindow, 1)
        XCTAssertTrue(strain.textLines.joined().contains(
            "两边各满 30 天后才对照"))
        let recovery = StressDeepeningPhase8.recoveryMonthlyCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.months.map(\.easeDays),
                       [0, 0, 0, 0, 0, 1, 1])
        // 只有 6 月有可判断记录且无恢复日；整月没记录的 7–10 月
        // 不算没有恢复日。
        XCTAssertEqual(recovery.priorZeroEaseMonths, 1)
        XCTAssertEqual(recovery.recentZeroEaseMonths, 0)
        XCTAssertEqual(recovery.latestEaseAgeDays, 17)
        let empty = StressDeepeningPhase8.recoveryMonthlyCalendar(
            days: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.months.count, 7)
        XCTAssertNil(empty.latestEaseAgeDays)
        XCTAssertTrue(empty.textLines.joined().contains(
            "还没有可判断的逐日结论"))
    }

    func testCloseComparisonAndCurrentMonthOnly() {
        // 6 个完整月每月 10 天偏负荷 + 10 天恢复（其余无记录），
        // 两边占比同为 50%，基本接近；本月只有偏负荷。
        var days: [RecoveryHistory.Day] = []
        for monthNumber in 6...11 {
            days += (1...20).map {
                on(2026, monthNumber, $0,
                   $0 <= 10 ? .consistentStrain : .consistentEase)
            }
        }
        days += [on(2026, 12, 17, .consistentStrain),
                 on(2026, 12, 18, .insufficient)]
        let strain = StressDeepeningPhase8.strainMonthlyCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.months.map(\.judgedDays),
                       [20, 20, 20, 20, 20, 20, 1])
        XCTAssertTrue(strain.textLines.joined().contains(
            "近 3 个完整月偏负荷约占 50%，此前 3 个月约占 50%，基本接近。"))
        let recovery = StressDeepeningPhase8.recoveryMonthlyCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.recentZeroEaseMonths, 0)
        XCTAssertEqual(recovery.latestEaseAgeDays, 28)
        XCTAssertTrue(recovery.textLines.joined().contains(
            "最近一个恢复日是 28 天前。"))
    }
}
