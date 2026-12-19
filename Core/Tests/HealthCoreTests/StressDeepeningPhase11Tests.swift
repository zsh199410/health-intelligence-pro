import XCTest
@testable import HealthCore

final class StressDeepeningPhase11Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核）；近 90 个完整日
    /// 为 2026 年 9 月 19 日至 12 月 17 日，今天不进窗口。
    private var now: Date {
        calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func at(_ month: Int, _ dayOfMonth: Int, _ hour: Int,
                    _ verdict: RecoveryComposition.Verdict?,
                    minute: Int = 0) -> RecoveryHistory.Day {
        RecoveryHistory.Day(
            date: calendar.date(from: DateComponents(
                year: 2026, month: month, day: dayOfMonth,
                hour: hour, minute: minute))!,
            verdict: verdict, judgedCount: 3)
    }

    /// 带时刻结论四段齐全，另有锚点 3 天与窗口外 3 条。
    /// 晨：偏负荷 2、恢复 1；午：偏负荷 1、平常 1；
    /// 晚：恢复 2；夜：偏负荷 1。
    private func fullDataset() -> [RecoveryHistory.Day] {
        [at(12, 14, 8, .consistentStrain),
         at(12, 15, 9, .consistentStrain),
         at(12, 16, 7, .consistentEase),
         at(12, 13, 13, .consistentStrain),
         at(12, 12, 15, .allTypical),
         at(12, 11, 20, .consistentEase),
         at(12, 10, 21, .consistentEase),
         at(12, 9, 1, .consistentStrain),
         // 只有日期锚点：偏负荷、恢复、依据不足各 1 天。
         at(12, 8, 0, .consistentStrain),
         at(12, 7, 0, .consistentEase),
         at(12, 6, 0, .insufficient),
         // 窗口外：9 月 18 日、今天、未来各 1 条。
         at(9, 18, 8, .consistentStrain),
         at(12, 18, 8, .consistentStrain),
         at(12, 19, 8, .consistentEase)]
    }

    func testStrainDaypartSharesAndAnchoredExcluded() {
        let result = StressDeepeningPhase11.strainDaypartCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.count, 4)
        XCTAssertEqual(result.dayparts.map(\.strainDays), [2, 1, 0, 1])
        XCTAssertEqual(result.dayparts.map(\.judgedDays), [3, 2, 2, 1])
        XCTAssertEqual(result.timestampedDays, 8)
        XCTAssertEqual(result.dayAnchoredDays, 3)
        XCTAssertEqual(result.anchoredJudgedDays, 2)
        XCTAssertEqual(result.anchoredStrainDays, 1)
        XCTAssertEqual(result.outsideWindow, 3)
        let text = result.textLines.joined(separator: "\n")
        // 晨 2/3≈67%，午 1/2=50%，晚 0/2=0%，夜 1/1=100%；
        // 锚点的偏负荷天不进任何时段，尤其不算夜间。
        XCTAssertTrue(text.contains(
            "晨（6–12时）：偏负荷 2 天（可判断 3 天，约占 67%）。"))
        XCTAssertTrue(text.contains(
            "午（12–18时）：偏负荷 1 天（可判断 2 天，约占 50%）。"))
        XCTAssertTrue(text.contains(
            "晚（18–24时）：偏负荷 0 天（可判断 2 天，约占 0%）。"))
        XCTAssertTrue(text.contains(
            "夜（0–6时）：偏负荷 1 天（可判断 1 天，约占 100%）。"))
        XCTAssertTrue(text.contains(
            "带时刻的偏负荷天数最多落在晨（6–12时）（2 天）。"))
        XCTAssertTrue(text.contains(
            "另有 3 天逐日结论只有日期、没有时刻信息，"
            + "已排除在时段分布外。"))
        XCTAssertTrue(text.contains("没有记录不等于没有负荷"))
    }

    func testRecoveryDaypartSharesAndAnchoredExcluded() {
        let result = StressDeepeningPhase11.recoveryDaypartCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.easeDays), [1, 0, 2, 0])
        XCTAssertEqual(result.dayparts.map(\.strainDays), [2, 1, 0, 1])
        XCTAssertEqual(result.dayparts.map(\.judgedDays), [3, 2, 2, 1])
        XCTAssertEqual(result.anchoredJudgedDays, 2)
        XCTAssertEqual(result.anchoredEaseDays, 1)
        let text = result.textLines.joined(separator: "\n")
        // 晨恢复 1/3≈33%，晚恢复 2/2=100%。
        XCTAssertTrue(text.contains(
            "晨（6–12时）：恢复 1 天、偏负荷 2 天"
            + "（可判断 3 天，恢复约占 33%）。"))
        XCTAssertTrue(text.contains(
            "晚（18–24时）：恢复 2 天、偏负荷 0 天"
            + "（可判断 2 天，恢复约占 100%）。"))
        XCTAssertTrue(text.contains(
            "带时刻的恢复天数最多落在晚（18–24时）（2 天）。"))
        XCTAssertTrue(text.contains("也不等于没有恢复"))
    }

    func testAnchoredOnlyCannotJudgeDaypart() {
        // 真实页面形状：逐日结论全是零点锚点。暂不能判断
        // 时段分布，只给整天构成，绝不把锚点算成夜间。
        let days = [at(12, 17, 0, .consistentStrain),
                    at(12, 16, 0, .consistentStrain),
                    at(12, 15, 0, .consistentEase),
                    at(12, 14, 0, .allTypical),
                    at(12, 13, 0, nil)]
        let strain = StressDeepeningPhase11.strainDaypartCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.timestampedDays, 0)
        XCTAssertEqual(strain.dayAnchoredDays, 5)
        XCTAssertEqual(strain.dayparts.map(\.judgedDays), [0, 0, 0, 0])
        XCTAssertNil(strain.dayparts[3].strainSharePercent)
        XCTAssertEqual(strain.anchoredJudgedDays, 4)
        XCTAssertEqual(strain.anchoredStrainDays, 2)
        let strainText = strain.textLines.joined(separator: "\n")
        XCTAssertTrue(strainText.contains(
            "暂不能判断偏负荷落在哪个时段；"
            + "这不等于没有负荷，更不等于夜间负荷。"))
        // 整天构成 2/4=50%，只能看整天、不能拆时段。
        XCTAssertTrue(strainText.contains(
            "这段时间整天构成：可判断 4 天、偏负荷 2 天"
            + "（约占 50%），只能看整天构成，不能拆到晨午晚夜。"))
        XCTAssertTrue(strainText.contains(
            "夜（0–6时）：暂无带时刻的逐日结论，"
            + "暂不能判断该时段偏负荷占比"
            + "（逐日结论无时刻信息，不算夜间）。"))
        let recovery = StressDeepeningPhase11.recoveryDaypartCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.anchoredEaseDays, 1)
        let recoveryText = recovery.textLines.joined(separator: "\n")
        XCTAssertTrue(recoveryText.contains(
            "暂不能判断恢复落在哪个时段；"
            + "这不等于没有恢复，更不等于夜间恢复。"))
        // 整天构成恢复 1/4=25%。
        XCTAssertTrue(recoveryText.contains(
            "这段时间整天构成：可判断 4 天、恢复 1 天"
            + "（约占 25%），只能看整天构成，不能拆到晨午晚夜。"))
    }

    func testDaypartBoundariesDedupAndEmpty() {
        // 段边界：6:00 与 11:59 晨、12:00 午、18:00 与
        // 23:59 晚、0:30 与 5:59 夜、0:00 锚点；
        // 窗口首日 9 月 19 日计入，9 月 18 日、今天、
        // 未来排除；同日多条只取最晚带时刻一条，
        // 同日锚点加带时刻以带时刻为准。
        let days = [at(9, 19, 8, .consistentStrain),
                    at(12, 17, 8, .consistentStrain),
                    at(12, 17, 20, .consistentEase),
                    at(12, 16, 0, .consistentStrain),
                    at(12, 16, 9, .consistentEase),
                    at(12, 15, 6, .consistentStrain),
                    at(12, 14, 11, .consistentEase, minute: 59),
                    at(12, 13, 12, .consistentStrain),
                    at(12, 12, 18, .consistentEase),
                    at(12, 11, 23, .consistentStrain, minute: 59),
                    at(12, 10, 0, .consistentEase, minute: 30),
                    at(12, 9, 5, .consistentStrain, minute: 59),
                    at(12, 8, 0, .consistentEase),
                    at(9, 18, 8, .consistentStrain),
                    at(12, 18, 8, .consistentStrain),
                    at(12, 19, 8, .consistentEase)]
        let strain = StressDeepeningPhase11.strainDaypartCalendar(
            days: days, now: now, calendar: calendar)
        // 晨偏负荷 2/可判断 4，午 1/1，晚 1/3，夜 1/2。
        XCTAssertEqual(strain.dayparts.map(\.strainDays), [2, 1, 1, 1])
        XCTAssertEqual(strain.dayparts.map(\.judgedDays), [4, 1, 3, 2])
        XCTAssertEqual(strain.timestampedDays, 10)
        XCTAssertEqual(strain.dayAnchoredDays, 1)
        XCTAssertEqual(strain.outsideWindow, 3)
        let recovery = StressDeepeningPhase11.recoveryDaypartCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.dayparts.map(\.easeDays), [2, 0, 2, 1])
        XCTAssertTrue(recovery.textLines.joined().contains(
            "晚（18–24时）：恢复 2 天、偏负荷 1 天"
            + "（可判断 3 天，恢复约占 67%）。"))
        // 只有晨段：其余三段缺段逐段点名。
        let morningOnly = StressDeepeningPhase11.strainDaypartCalendar(
            days: [at(12, 17, 8, .consistentStrain)],
            now: now, calendar: calendar)
        XCTAssertTrue(morningOnly.textLines.joined().contains(
            "午（12–18时）、晚（18–24时）、夜（0–6时）"
            + "暂无可判断记录，缺段不等于该时段没有负荷。"))
        // 空态与只有依据不足/无记录：占比为 nil，不报 0%。
        let empty = StressDeepeningPhase11.recoveryDaypartCalendar(
            days: [at(12, 17, 8, .insufficient), at(12, 16, 0, nil)],
            now: now, calendar: calendar)
        XCTAssertEqual(empty.dayparts.map(\.judgedDays), [0, 0, 0, 0])
        XCTAssertNil(empty.dayparts[0].easeSharePercent)
        XCTAssertTrue(empty.textLines.joined().contains(
            "还没有可判断的逐日结论；没有记录不等于没有恢复。"))
    }
}
