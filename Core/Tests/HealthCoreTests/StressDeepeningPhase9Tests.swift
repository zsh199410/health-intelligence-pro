import XCTest
@testable import HealthCore

final class StressDeepeningPhase9Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核）；3 个完整季度为
    /// 2026 年第 1–3 季度，本季至今 79 天（10 月 1 日至 12 月 18 日）。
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

    /// 第 1、2 季度每月前 15 天偏负荷、其余恢复；第 3 季度
    /// 7、8 月整月偏负荷，9 月前 25 天偏负荷、后 5 天恢复；
    /// 本季 10、11 月整月偏负荷，12 月 1–17 日偏负荷、18 日恢复。
    /// 另加窗口外与未来各 1 天。
    private func fullDataset() -> [RecoveryHistory.Day] {
        var days: [RecoveryHistory.Day] = []
        days += month(1, strainDays: 15, totalDays: 31)
        days += month(2, strainDays: 15, totalDays: 28)
        days += month(3, strainDays: 15, totalDays: 31)
        days += month(4, strainDays: 15, totalDays: 30)
        days += month(5, strainDays: 15, totalDays: 31)
        days += month(6, strainDays: 15, totalDays: 30)
        days += month(7, strainDays: 31, totalDays: 31)
        days += month(8, strainDays: 31, totalDays: 31)
        days += month(9, strainDays: 25, totalDays: 30)
        days += month(10, strainDays: 31, totalDays: 31)
        days += month(11, strainDays: 30, totalDays: 30)
        days += month(12, strainDays: 17, totalDays: 18)
        days += [on(2025, 12, 31, .consistentStrain),
                 on(2026, 12, 25, .consistentEase)]
        return days
    }

    func testStrainQuarterlySharesAndComparison() {
        let result = StressDeepeningPhase9.strainQuarterlyCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.count, 4)
        XCTAssertEqual(result.quarters.map(\.strainDays),
                       [45, 45, 87, 78])
        XCTAssertEqual(result.quarters.map(\.judgedDays),
                       [90, 91, 92, 79])
        XCTAssertEqual(result.quarters.map(\.elapsedDays),
                       [90, 91, 92, 79])
        XCTAssertEqual(result.quarters[2].strainByMonth, [31, 31, 25])
        XCTAssertEqual(result.quarters.last?.strainByMonth, [31, 30, 17])
        XCTAssertEqual(result.quarters.last?.label,
                       "本季至今（2026年第4季度）")
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        let text = result.textLines.joined(separator: "\n")
        // 上一完整季 45/91≈49%，最近完整季 87/92≈95%；差值按未四舍五入的
        // 百分比算 94.57−49.45≈45.11，高约 45 个百分点（不是 95−49）。
        XCTAssertTrue(text.contains(
            "最近一个完整季度偏负荷约占 95%，上一个完整季度约占 49%，"
            + "最近一个完整季度高约 45 个百分点。"))
        XCTAssertTrue(text.contains("季内三个月依次 31、31、25 天"))
        XCTAssertTrue(text.contains("本季还没过完，单独列出不与整季比"))
        XCTAssertTrue(text.contains("没有记录不等于没有负荷"))
    }

    func testRecoveryQuarterlyZeroEaseStretchAndLatest() {
        let result = StressDeepeningPhase9.recoveryQuarterlyCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.easeDays),
                       [45, 46, 5, 1])
        XCTAssertEqual(result.quarters[2].easeByMonth, [0, 0, 5])
        XCTAssertEqual(result.zeroEaseQuarters, 0)
        // 7 月 1 日至 9 月 25 日连续没有恢复日：31+31+25=87 天。
        XCTAssertEqual(result.longestNoEaseStretchDays, 87)
        XCTAssertEqual(result.latestEaseAgeDays, 0)
        let text = result.textLines.joined(separator: "\n")
        // 上一完整季恢复 46/91≈51%，最近完整季 5/92≈5%；差值按未四舍五入的
        // 百分比算 50.55−5.43≈45.11，低约 45 个百分点（不是 51−5）。
        XCTAssertTrue(text.contains(
            "最近一个完整季度恢复日约占 5%，上一个完整季度约占 51%，"
            + "最近一个完整季度低约 45 个百分点。"))
        XCTAssertTrue(text.contains("3 个完整季度里 0 个季度没有恢复日"))
        XCTAssertTrue(text.contains("最长一段 87 天没有恢复日"))
        XCTAssertTrue(text.contains("最近一个恢复日是今天。"))
        // 满数据时尾句口径为「没有记录或依据不足…也不等于没有恢复」。
        XCTAssertTrue(text.contains("也不等于没有恢复"))
    }

    func testQuarterBoundaryInsufficientAndEmpty() {
        // 2025 年 12 月 31 日窗口外、2026 年 1 月 1 日首季、
        // 9 月 30 日末完整季、10 月 1 日本季；可判断不足 30 不对照。
        let days = [on(2025, 12, 31, .consistentStrain),
                    on(2026, 1, 1, .consistentStrain),
                    on(2026, 9, 30, .consistentEase),
                    on(2026, 10, 1, .consistentEase)]
        let strain = StressDeepeningPhase9.strainQuarterlyCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.quarters.map(\.strainDays), [1, 0, 0, 0])
        XCTAssertEqual(strain.quarters.map(\.judgedDays), [1, 0, 1, 1])
        XCTAssertEqual(strain.outsideWindow, 1)
        XCTAssertTrue(strain.textLines.joined().contains(
            "两边各满 30 天后才对照"))
        let recovery = StressDeepeningPhase9.recoveryQuarterlyCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.quarters.map(\.easeDays), [0, 0, 1, 1])
        // 只有第 1 季度有可判断记录且无恢复日；整季没记录的
        // 第 2 季度不算没有恢复日。
        XCTAssertEqual(recovery.zeroEaseQuarters, 1)
        // 10 月 1 日距 12 月 18 日为 78 天。
        XCTAssertEqual(recovery.latestEaseAgeDays, 78)
        let empty = StressDeepeningPhase9.recoveryQuarterlyCalendar(
            days: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.quarters.count, 4)
        XCTAssertNil(empty.latestEaseAgeDays)
        XCTAssertTrue(empty.textLines.joined().contains(
            "还没有可判断的逐日结论"))
    }

    func testCloseComparisonAndCurrentQuarterOnly() {
        // 第 2、3 季度各在首月记 15 天偏负荷 + 15 天恢复，
        // 两边占比同为 50%，基本接近；本季只有偏负荷与依据不足。
        var days: [RecoveryHistory.Day] = []
        days += (1...30).map {
            on(2026, 4, $0, $0 <= 15 ? .consistentStrain : .consistentEase)
        }
        days += (1...30).map {
            on(2026, 7, $0, $0 <= 15 ? .consistentStrain : .consistentEase)
        }
        days += [on(2026, 12, 17, .consistentStrain),
                 on(2026, 12, 18, .insufficient)]
        let strain = StressDeepeningPhase9.strainQuarterlyCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.quarters.map(\.judgedDays), [0, 30, 30, 1])
        XCTAssertTrue(strain.textLines.joined().contains(
            "最近一个完整季度偏负荷约占 50%，上一个完整季度约占 50%，基本接近。"))
        let recovery = StressDeepeningPhase9.recoveryQuarterlyCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.zeroEaseQuarters, 0)
        // 最近恢复日 7 月 30 日，距 12 月 18 日为 141 天。
        XCTAssertEqual(recovery.latestEaseAgeDays, 141)
        XCTAssertTrue(recovery.textLines.joined().contains(
            "最近一个恢复日是 141 天前。"))
    }
}
