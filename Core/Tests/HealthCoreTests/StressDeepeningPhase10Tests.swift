import XCTest
@testable import HealthCore

final class StressDeepeningPhase10Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核）；上一个完整自然年
    /// 2025 年共 365 天，本年至今 352 天（1 月 1 日至 12 月 18 日）。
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
    private func month(_ year: Int, _ month: Int, strainDays: Int,
                       totalDays: Int) -> [RecoveryHistory.Day] {
        (1...totalDays).map {
            on(year, month, $0,
               $0 <= strainDays ? .consistentStrain : .consistentEase)
        }
    }

    /// 2025 年每月前 10 天偏负荷、其余恢复；2026 年 1–9 月
    /// 每月前 15 天偏负荷、其余恢复，10、11 月整月偏负荷，
    /// 12 月 1–17 日偏负荷、18 日恢复。另加窗口外与未来各 1 天。
    private func fullDataset() -> [RecoveryHistory.Day] {
        var days: [RecoveryHistory.Day] = []
        let monthDays2025 = [31, 28, 31, 30, 31, 30,
                             31, 31, 30, 31, 30, 31]
        for (index, total) in monthDays2025.enumerated() {
            days += month(2025, index + 1, strainDays: 10, totalDays: total)
        }
        let monthDays2026 = [31, 28, 31, 30, 31, 30, 31, 31, 30]
        for (index, total) in monthDays2026.enumerated() {
            days += month(2026, index + 1, strainDays: 15, totalDays: total)
        }
        days += month(2026, 10, strainDays: 31, totalDays: 31)
        days += month(2026, 11, strainDays: 30, totalDays: 30)
        days += month(2026, 12, strainDays: 17, totalDays: 18)
        days += [on(2024, 12, 31, .consistentStrain),
                 on(2026, 12, 25, .consistentEase)]
        return days
    }

    func testStrainAnnualSharesAndQuarterSplit() {
        let result = StressDeepeningPhase10.strainAnnualCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.years.count, 2)
        // 2025 年偏负荷 10×12=120 天；2026 年 15×9+31+30+17=213 天。
        XCTAssertEqual(result.years.map(\.strainDays), [120, 213])
        XCTAssertEqual(result.years.map(\.judgedDays), [365, 352])
        XCTAssertEqual(result.years.map(\.elapsedDays), [365, 352])
        XCTAssertEqual(result.years[0].strainByQuarter, [30, 30, 30, 30])
        XCTAssertEqual(result.years[1].strainByQuarter, [45, 45, 45, 78])
        XCTAssertEqual(result.years[0].label, "2025年（完整年）")
        XCTAssertEqual(result.years[1].label, "本年至今（2026年）")
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        let text = result.textLines.joined(separator: "\n")
        // 120/365≈33%，213/352≈61%；两年不直接比多少。
        XCTAssertTrue(text.contains(
            "2025年（完整年）：偏负荷 120 天（可判断 365/365 天，"
            + "约占 33%，年内四季依次 30、30、30、30 天）"))
        XCTAssertTrue(text.contains(
            "本年至今（2026年）：偏负荷 213 天（可判断 352/352 天，"
            + "约占 61%，年内四季依次 45、45、45、78 天）"))
        XCTAssertTrue(text.contains("两年不直接比多少"))
        XCTAssertTrue(text.contains("上一年大半落在近 370 天读取窗外"))
        XCTAssertTrue(text.contains("没有记录不等于没有负荷"))
    }

    func testRecoveryAnnualStretchAndLatest() {
        let result = StressDeepeningPhase10.recoveryAnnualCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        // 2025 年恢复 365−120=245 天；2026 年恢复 352−213=139 天。
        XCTAssertEqual(result.years.map(\.easeDays), [245, 139])
        XCTAssertEqual(result.years[0].easeByQuarter, [60, 61, 62, 62])
        XCTAssertEqual(result.years[1].easeByQuarter, [45, 46, 47, 1])
        // 本年最长无恢复段为 10 月 1 日至 12 月 17 日：31+30+17=78 天。
        XCTAssertEqual(result.longestNoEaseStretchDays, 78)
        XCTAssertEqual(result.latestEaseAgeDays, 0)
        let text = result.textLines.joined(separator: "\n")
        // 本年恢复 139/352≈39%。
        XCTAssertTrue(text.contains(
            "本年至今（2026年）：恢复 139 天、偏负荷 213 天"
            + "（可判断 352/352 天，恢复约占 39%，"
            + "年内四季依次 45、46、47、1 天）"))
        XCTAssertTrue(text.contains("本年至今最长一段 78 天没有恢复日"))
        XCTAssertTrue(text.contains("最近一个恢复日是今天。"))
        XCTAssertTrue(text.contains("也不等于没有恢复"))
    }

    func testYearBoundaryAndEmpty() {
        // 2024 年 12 月 31 日窗口外、2025 年 1 月 1 日与 12 月 31 日
        // 属上一年、2026 年 1 月 1 日本年；今天依据不足不进分母。
        let days = [on(2024, 12, 31, .consistentStrain),
                    on(2025, 1, 1, .consistentStrain),
                    on(2025, 12, 31, .consistentEase),
                    on(2026, 1, 1, .consistentEase),
                    on(2026, 12, 18, .insufficient)]
        let strain = StressDeepeningPhase10.strainAnnualCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.years.map(\.strainDays), [1, 0])
        XCTAssertEqual(strain.years.map(\.judgedDays), [2, 1])
        XCTAssertEqual(strain.years[0].strainByQuarter, [1, 0, 0, 0])
        XCTAssertEqual(strain.years[1].strainByQuarter, [0, 0, 0, 0])
        XCTAssertEqual(strain.outsideWindow, 1)
        XCTAssertEqual(strain.futureExcluded, 0)
        let recovery = StressDeepeningPhase10.recoveryAnnualCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.years.map(\.easeDays), [1, 1])
        XCTAssertEqual(recovery.years[0].easeByQuarter, [0, 0, 0, 1])
        // 最近恢复日 2026 年 1 月 1 日，距 12 月 18 日为 351 天；
        // 本年 1 月 2 日起至今天共 351 天没有恢复日。
        XCTAssertEqual(recovery.latestEaseAgeDays, 351)
        XCTAssertEqual(recovery.longestNoEaseStretchDays, 351)
        XCTAssertTrue(recovery.textLines.joined().contains(
            "最近一个恢复日是 351 天前。"))
        let empty = StressDeepeningPhase10.recoveryAnnualCalendar(
            days: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.years.count, 2)
        XCTAssertNil(empty.latestEaseAgeDays)
        XCTAssertTrue(empty.textLines.joined().contains(
            "还没有可判断的逐日结论"))
    }

    func testPreviousYearZeroEaseAndNoEaseYet() {
        // 上一年只有年末两天偏负荷记录、本年只有偏负荷与依据不足：
        // 上一年无恢复日须明示读窗低估，不等于全年没有恢复。
        let days = [on(2025, 12, 30, .consistentStrain),
                    on(2025, 12, 31, .consistentStrain),
                    on(2026, 12, 17, .consistentStrain),
                    on(2026, 12, 18, .insufficient)]
        let strain = StressDeepeningPhase10.strainAnnualCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.years.map(\.judgedDays), [2, 1])
        XCTAssertTrue(strain.textLines.joined().contains(
            "2025年（完整年）：偏负荷 2 天（可判断 2/365 天，约占 100%"))
        let recovery = StressDeepeningPhase10.recoveryAnnualCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.years.map(\.easeDays), [0, 0])
        XCTAssertNil(recovery.latestEaseAgeDays)
        // 本年至今 352 天都没有恢复日（没记录也算并明示）。
        XCTAssertEqual(recovery.longestNoEaseStretchDays, 352)
        let text = recovery.textLines.joined(separator: "\n")
        XCTAssertTrue(text.contains(
            "上一年记录里没有恢复日（大半在读取窗外，不等于全年没有恢复）"))
        XCTAssertTrue(text.contains("这段时间还没有出现恢复日。"))
        XCTAssertTrue(text.contains("本年至今最长一段 352 天没有恢复日"))
    }
}
