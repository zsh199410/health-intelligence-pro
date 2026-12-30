import XCTest
@testable import HealthCore

final class StressDeepeningPhase13Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核）；近 90 个完整日
    /// 为 2026 年 9 月 19 日至 12 月 17 日，周一至周日
    /// 天数依次 13、13、13、13、12、13、13，今天不进窗口。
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

    /// 周一偏负荷+恢复、周二偏负荷×2、周三恢复+平常、
    /// 周四偏负荷+依据不足、周五恢复、周六恢复+偏负荷、
    /// 周日平常+无结论；另有窗口外、今天、未来各 1 条。
    private func fullDataset() -> [RecoveryHistory.Day] {
        [at(12, 14, 0, .consistentStrain),
         at(12, 7, 8, .consistentEase),
         at(12, 15, 8, .consistentStrain),
         at(12, 8, 8, .consistentStrain),
         at(12, 16, 8, .consistentEase),
         at(12, 9, 8, .allTypical),
         at(12, 17, 8, .consistentStrain),
         at(12, 10, 8, .insufficient),
         at(12, 11, 8, .consistentEase),
         at(12, 12, 8, .consistentEase),
         at(12, 5, 8, .consistentStrain),
         at(12, 13, 8, .allTypical),
         at(12, 6, 8, nil),
         at(9, 18, 8, .consistentStrain),
         at(12, 18, 8, .consistentStrain),
         at(12, 19, 8, .consistentEase)]
    }

    func testStrainWeekdayShares() {
        let result = StressDeepeningPhase13.strainWeekdayCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.weekdays.count, 7)
        XCTAssertEqual(result.weekdays.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.weekdays.map(\.conclusionDays),
                       [2, 2, 2, 2, 1, 2, 2])
        XCTAssertEqual(result.weekdays.map(\.strainDays),
                       [1, 2, 0, 1, 0, 1, 0])
        XCTAssertEqual(result.weekdays.map(\.judgedDays),
                       [2, 2, 2, 1, 1, 2, 1])
        XCTAssertEqual(result.weekdays.map(\.unjudgedDays),
                       [0, 0, 0, 1, 0, 0, 1])
        XCTAssertEqual(result.outsideWindow, 3)
        let text = result.textLines.joined(separator: "\n")
        // 周一偏负荷 1/2=50%（12 月 14 日零点锚点按周一
        // 计入），周二 2/2=100%，周五 0/1=0%。
        XCTAssertTrue(text.contains(
            "周一：偏负荷 1 天（可判断 2 天，约占 50%；"
            + "窗口内该星期 13 天）。"))
        XCTAssertTrue(text.contains(
            "周二：偏负荷 2 天（可判断 2 天，约占 100%；"
            + "窗口内该星期 13 天）。"))
        XCTAssertTrue(text.contains(
            "周五：偏负荷 0 天（可判断 1 天，约占 0%；"
            + "窗口内该星期 12 天）。"))
        // 最高周二、周四并列 100%，最低周三、周五、周日 0%。
        XCTAssertTrue(text.contains(
            "偏负荷占比最高的是周二、周四（约占 100%）、"
            + "最低的是周三、周五、周日（约占 0%），"
            + "相差约 100 个百分点。"))
        XCTAssertTrue(text.contains("节假日与调休不识别"))
        XCTAssertTrue(text.contains("也不判断哪天更好"))
    }

    func testRecoveryWeekdayShares() {
        let result = StressDeepeningPhase13.recoveryWeekdayCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.weekdays.map(\.easeDays),
                       [1, 0, 1, 0, 1, 1, 0])
        XCTAssertEqual(result.weekdays.map(\.strainDays),
                       [1, 2, 0, 1, 0, 1, 0])
        XCTAssertEqual(result.weekdays.map(\.judgedDays),
                       [2, 2, 2, 1, 1, 2, 1])
        let text = result.textLines.joined(separator: "\n")
        // 周五恢复 1/1=100%，周日恢复 0/1=0%。
        XCTAssertTrue(text.contains(
            "周五：恢复 1 天、偏负荷 0 天（可判断 1 天，"
            + "恢复约占 100%；窗口内该星期 12 天）。"))
        XCTAssertTrue(text.contains(
            "周日：恢复 0 天、偏负荷 0 天（可判断 1 天，"
            + "恢复约占 0%；窗口内该星期 13 天）。"))
        // 最高周五 100%，最低周二、周四、周日 0%。
        XCTAssertTrue(text.contains(
            "恢复占比最高的是周五（约占 100%）、"
            + "最低的是周二、周四、周日（约占 0%），"
            + "相差约 100 个百分点。"))
        XCTAssertTrue(text.contains("也不等于没有恢复"))
    }

    func testBoundariesDedupAndMissingWeekdays() {
        // 窗口首日 9 月 19 日周六计入周六；12 月 13 日
        // 周日 23:59 为周日，12 月 14 日周一 0:00 为周一；
        // 12 月 17 日周四同日两条只取最晚的恢复结论；
        // 9 月 18 日、今天与未来排除；周二、周三、周五
        // 缺天逐天点名。
        let days = [at(9, 19, 8, .consistentStrain),
                    at(12, 13, 23, .consistentEase, minute: 59),
                    at(12, 14, 0, .consistentStrain),
                    at(12, 17, 8, .consistentStrain),
                    at(12, 17, 20, .consistentEase),
                    at(9, 18, 8, .consistentEase),
                    at(12, 18, 8, .consistentStrain),
                    at(12, 19, 8, .consistentEase)]
        let strain = StressDeepeningPhase13.strainWeekdayCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.weekdays.map(\.conclusionDays),
                       [1, 0, 0, 1, 0, 1, 1])
        XCTAssertEqual(strain.weekdays.map(\.strainDays),
                       [1, 0, 0, 0, 0, 1, 0])
        XCTAssertEqual(strain.weekdays.map(\.judgedDays),
                       [1, 0, 0, 1, 0, 1, 1])
        XCTAssertEqual(strain.outsideWindow, 3)
        let strainText = strain.textLines.joined(separator: "\n")
        XCTAssertTrue(strainText.contains(
            "周二：暂无可判断的逐日结论，暂不能判断偏负荷占比"
            + "（没记录不等于那几天没有负荷）。"))
        XCTAssertTrue(strainText.contains(
            "周五：暂无可判断的逐日结论，暂不能判断偏负荷占比"))
        let recovery = StressDeepeningPhase13.recoveryWeekdayCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.weekdays.map(\.easeDays),
                       [0, 0, 0, 1, 0, 0, 1])
        XCTAssertTrue(recovery.textLines.joined().contains(
            "周四：恢复 1 天、偏负荷 0 天（可判断 1 天，"
            + "恢复约占 100%；窗口内该星期 13 天）。"))
    }

    func testSingleWeekdayAndEmptyState() {
        // 只有周一可判断：其余星期占比为 nil，不报 0%，
        // 也不拿单天作比较。
        let mondayOnly = StressDeepeningPhase13.strainWeekdayCalendar(
            days: [at(12, 14, 8, .consistentStrain)],
            now: now, calendar: calendar)
        XCTAssertEqual(mondayOnly.weekdays.map(\.judgedDays),
                       [1, 0, 0, 0, 0, 0, 0])
        XCTAssertNil(mondayOnly.weekdays[1].strainSharePercent)
        XCTAssertNil(mondayOnly.weekdays[6].strainSharePercent)
        let mondayText = mondayOnly.textLines.joined(separator: "\n")
        XCTAssertTrue(mondayText.contains(
            "周日：暂无可判断的逐日结论，暂不能判断偏负荷占比"
            + "（没记录不等于那几天没有负荷）。"))
        XCTAssertTrue(mondayText.contains(
            "只有一个星期有可判断记录，暂不能比较各星期偏负荷占比"))
        // 空态与只有依据不足/无结论：占比为 nil，不报 0%。
        let empty = StressDeepeningPhase13.recoveryWeekdayCalendar(
            days: [at(12, 17, 8, .insufficient),
                   at(12, 13, 8, nil)],
            now: now, calendar: calendar)
        XCTAssertEqual(empty.weekdays.map(\.judgedDays),
                       [0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(empty.weekdays.map(\.unjudgedDays),
                       [0, 0, 0, 1, 0, 0, 1])
        XCTAssertNil(empty.weekdays[0].easeSharePercent)
        XCTAssertTrue(empty.textLines.joined().contains(
            "还没有可判断的逐日结论，暂不能判断各星期"
            + "恢复占比；没有记录不等于没有恢复。"))
    }
}
