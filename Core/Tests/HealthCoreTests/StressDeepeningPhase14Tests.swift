import XCTest
@testable import HealthCore

final class StressDeepeningPhase14Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核）；近 365 个完整日
    /// 为 2025 年 12 月 18 日至 2026 年 12 月 17 日，一月至
    /// 十二月窗口天数依次 31、28、31、30、31、30、31、31、
    /// 30、31、30、31（十二月含去年 14 天与今年 17 天，
    /// 跨年同月合并），今天不进窗口。
    private var now: Date {
        calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func at(_ year: Int, _ month: Int, _ dayOfMonth: Int,
                    _ hour: Int,
                    _ verdict: RecoveryComposition.Verdict?,
                    minute: Int = 0) -> RecoveryHistory.Day {
        RecoveryHistory.Day(
            date: calendar.date(from: DateComponents(
                year: year, month: month, day: dayOfMonth,
                hour: hour, minute: minute))!,
            verdict: verdict, judgedCount: 3)
    }

    /// 一月偏负荷+恢复、二月偏负荷×2、三月恢复+平常、
    /// 四月偏负荷+依据不足、五月恢复、六月恢复+偏负荷、
    /// 七月平常+无结论、八月偏负荷+恢复+平常、九月恢复×2、
    /// 十月偏负荷+平常、十一月平常、十二月去年偏负荷+
    /// 今年恢复（跨年合并）；另有窗口外、今天、未来各 1 条。
    private func fullDataset() -> [RecoveryHistory.Day] {
        [at(2026, 1, 10, 8, .consistentStrain),
         at(2026, 1, 20, 8, .consistentEase),
         at(2026, 2, 10, 8, .consistentStrain),
         at(2026, 2, 20, 8, .consistentStrain),
         at(2026, 3, 10, 8, .consistentEase),
         at(2026, 3, 20, 8, .allTypical),
         at(2026, 4, 10, 8, .consistentStrain),
         at(2026, 4, 20, 8, .insufficient),
         at(2026, 5, 10, 8, .consistentEase),
         at(2026, 6, 10, 8, .consistentEase),
         at(2026, 6, 20, 8, .consistentStrain),
         at(2026, 7, 10, 8, .allTypical),
         at(2026, 7, 20, 8, nil),
         at(2026, 8, 5, 8, .consistentStrain),
         at(2026, 8, 15, 8, .consistentEase),
         at(2026, 8, 25, 8, .allTypical),
         at(2026, 9, 10, 8, .consistentEase),
         at(2026, 9, 20, 8, .consistentEase),
         at(2026, 10, 10, 8, .consistentStrain),
         at(2026, 10, 20, 8, .allTypical),
         at(2026, 11, 10, 8, .allTypical),
         at(2025, 12, 20, 8, .consistentStrain),
         at(2026, 12, 10, 8, .consistentEase),
         at(2025, 12, 17, 8, .consistentStrain),
         at(2026, 12, 18, 8, .consistentStrain),
         at(2026, 12, 19, 8, .consistentEase)]
    }

    func testStrainMonthShares() {
        let result = StressDeepeningPhase14.strainMonthCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 12)
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.conclusionDays),
                       [2, 2, 2, 2, 1, 2, 2, 3, 2, 2, 1, 2])
        XCTAssertEqual(result.months.map(\.strainDays),
                       [1, 2, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1])
        // 恢复日也计可判断天数：一月、十二月可判断均为 2。
        XCTAssertEqual(result.months.map(\.judgedDays),
                       [2, 2, 2, 1, 1, 2, 1, 3, 2, 2, 1, 2])
        XCTAssertEqual(result.months.map(\.unjudgedDays),
                       [0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0])
        XCTAssertEqual(result.outsideWindow, 3)
        let text = result.textLines.joined(separator: "\n")
        // 一月偏负荷 1/2=50%，二月 2/2=100%，八月 1/3 约 33%，
        // 十二月去年与今年合并 1/2=50%。
        XCTAssertTrue(text.contains(
            "一月：偏负荷 1 天（可判断 2 天，约占 50%；"
            + "窗口内该月 31 天）。"))
        XCTAssertTrue(text.contains(
            "二月：偏负荷 2 天（可判断 2 天，约占 100%；"
            + "窗口内该月 28 天）。"))
        XCTAssertTrue(text.contains(
            "八月：偏负荷 1 天（可判断 3 天，约占 33%；"
            + "窗口内该月 31 天）。"))
        XCTAssertTrue(text.contains(
            "十二月：偏负荷 1 天（可判断 2 天，约占 50%；"
            + "窗口内该月 31 天）。"))
        // 最高二月、四月并列 100%，最低三月、五月、七月、
        // 九月、十一月 0%。
        XCTAssertTrue(text.contains(
            "偏负荷占比最高的是二月、四月（约占 100%）、"
            + "最低的是三月、五月、七月、九月、十一月"
            + "（约占 0%），相差约 100 个百分点。"))
        XCTAssertTrue(text.contains("不同年份的同一个月合并计算"))
        XCTAssertTrue(text.contains("也不判断哪个月更好"))
    }

    func testRecoveryMonthShares() {
        let result = StressDeepeningPhase14.recoveryMonthCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.easeDays),
                       [1, 0, 1, 0, 1, 1, 0, 1, 2, 0, 0, 1])
        XCTAssertEqual(result.months.map(\.strainDays),
                       [1, 2, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1])
        XCTAssertEqual(result.months.map(\.judgedDays),
                       [2, 2, 2, 1, 1, 2, 1, 3, 2, 2, 1, 2])
        let text = result.textLines.joined(separator: "\n")
        // 五月恢复 1/1=100%，十一月恢复 0/1=0%。
        XCTAssertTrue(text.contains(
            "五月：恢复 1 天、偏负荷 0 天（可判断 1 天，"
            + "恢复约占 100%；窗口内该月 31 天）。"))
        XCTAssertTrue(text.contains(
            "十一月：恢复 0 天、偏负荷 0 天（可判断 1 天，"
            + "恢复约占 0%；窗口内该月 30 天）。"))
        // 最高五月、九月并列 100%，最低二月、四月、七月、
        // 十月、十一月 0%。
        XCTAssertTrue(text.contains(
            "恢复占比最高的是五月、九月（约占 100%）、"
            + "最低的是二月、四月、七月、十月、十一月"
            + "（约占 0%），相差约 100 个百分点。"))
        XCTAssertTrue(text.contains("也不等于没有恢复"))
    }

    func testBoundariesDedupAndMissingMonths() {
        // 窗口首日去年 12 月 18 日零点锚点计入十二月；
        // 今年 1 月 1 日零点为一月，2 月 28 日 23:59 为二月，
        // 3 月 1 日零点为三月；12 月 17 日同日两条只取最晚
        // 的恢复结论；去年 12 月 17 日、今天与未来排除；
        // 四月至十一月缺月逐月点名。
        let days = [at(2025, 12, 18, 0, .consistentStrain),
                    at(2026, 1, 1, 0, .consistentEase),
                    at(2026, 2, 28, 23, .consistentStrain, minute: 59),
                    at(2026, 3, 1, 0, .consistentEase),
                    at(2026, 12, 17, 8, .consistentStrain),
                    at(2026, 12, 17, 20, .consistentEase),
                    at(2025, 12, 17, 8, .consistentEase),
                    at(2026, 12, 18, 8, .consistentStrain),
                    at(2026, 12, 19, 8, .consistentEase)]
        let strain = StressDeepeningPhase14.strainMonthCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.months.map(\.conclusionDays),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(strain.months.map(\.strainDays),
                       [0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertEqual(strain.months.map(\.judgedDays),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(strain.outsideWindow, 3)
        let strainText = strain.textLines.joined(separator: "\n")
        XCTAssertTrue(strainText.contains(
            "四月：暂无可判断的逐日结论，暂不能判断偏负荷占比"
            + "（没记录不等于那个月没有负荷，也不等于正常）。"))
        XCTAssertTrue(strainText.contains(
            "十一月：暂无可判断的逐日结论，暂不能判断偏负荷占比"))
        let recovery = StressDeepeningPhase14.recoveryMonthCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.months.map(\.easeDays),
                       [1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertTrue(recovery.textLines.joined().contains(
            "十二月：恢复 1 天、偏负荷 1 天（可判断 2 天，"
            + "恢复约占 50%；窗口内该月 31 天）。"))
    }

    func testSingleMonthAndEmptyState() {
        // 只有十二月可判断：其余月份占比为 nil，不报 0%，
        // 也不拿单月作比较。
        let decemberOnly = StressDeepeningPhase14.strainMonthCalendar(
            days: [at(2026, 12, 10, 8, .consistentStrain)],
            now: now, calendar: calendar)
        XCTAssertEqual(decemberOnly.months.map(\.judgedDays),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertNil(decemberOnly.months[0].strainSharePercent)
        XCTAssertNil(decemberOnly.months[10].strainSharePercent)
        let decemberText = decemberOnly.textLines.joined(
            separator: "\n")
        XCTAssertTrue(decemberText.contains(
            "一月：暂无可判断的逐日结论，暂不能判断偏负荷占比"
            + "（没记录不等于那个月没有负荷，也不等于正常）。"))
        XCTAssertTrue(decemberText.contains(
            "只有一个月份有可判断记录，暂不能比较各月偏负荷占比"))
        // 空态与只有依据不足/无结论：占比为 nil，不报 0%，
        // 尾句与满数据分支不同。
        let empty = StressDeepeningPhase14.recoveryMonthCalendar(
            days: [at(2026, 12, 17, 8, .insufficient),
                   at(2026, 1, 10, 8, nil)],
            now: now, calendar: calendar)
        XCTAssertEqual(empty.months.map(\.judgedDays),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(empty.months.map(\.unjudgedDays),
                       [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertNil(empty.months[0].easeSharePercent)
        XCTAssertTrue(empty.textLines.joined().contains(
            "还没有可判断的逐日结论，暂不能判断各月"
            + "恢复占比；没有记录不等于没有恢复，也不等于正常。"))
    }
}
