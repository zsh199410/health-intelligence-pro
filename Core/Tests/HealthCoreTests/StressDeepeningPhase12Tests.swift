import XCTest
@testable import HealthCore

final class StressDeepeningPhase12Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核）；近 90 个完整日
    /// 为 2026 年 9 月 19 日至 12 月 17 日，其中工作日
    /// 64 天、周末 26 天，今天不进窗口。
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

    /// 工作日：偏负荷 2、恢复 1、平常 1、依据不足 1；
    /// 周末：恢复 2、偏负荷 1、平常 1、无结论 1。
    /// 另有窗口外、今天、未来各 1 条。
    private func fullDataset() -> [RecoveryHistory.Day] {
        [at(12, 14, 0, .consistentStrain),
         at(12, 15, 8, .consistentStrain),
         at(12, 16, 8, .consistentEase),
         at(12, 17, 8, .allTypical),
         at(12, 11, 8, .insufficient),
         at(12, 12, 8, .consistentEase),
         at(12, 13, 8, .consistentEase),
         at(12, 6, 8, .consistentStrain),
         at(12, 5, 8, .allTypical),
         at(11, 29, 8, nil),
         at(9, 18, 8, .consistentStrain),
         at(12, 18, 8, .consistentStrain),
         at(12, 19, 8, .consistentEase)]
    }

    func testStrainWeekdayWeekendShares() {
        let result = StressDeepeningPhase12.strainDayKindCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.dayKinds.count, 2)
        XCTAssertEqual(result.dayKinds.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.dayKinds.map(\.conclusionDays), [5, 5])
        XCTAssertEqual(result.dayKinds.map(\.strainDays), [2, 1])
        XCTAssertEqual(result.dayKinds.map(\.judgedDays), [4, 4])
        XCTAssertEqual(result.dayKinds.map(\.unjudgedDays), [1, 1])
        XCTAssertEqual(result.outsideWindow, 3)
        let text = result.textLines.joined(separator: "\n")
        // 工作日偏负荷 2/4=50%，周末 1/4=25%，相差 25 个百分点；
        // 12 月 14 日零点锚点按周一正常计入工作日。
        XCTAssertTrue(text.contains(
            "工作日（周一至周五）：偏负荷 2 天（可判断 4 天，"
            + "约占 50%；窗口内该边 64 天）。"))
        XCTAssertTrue(text.contains(
            "周末（周六、周日）：偏负荷 1 天（可判断 4 天，"
            + "约占 25%；窗口内该边 26 天）。"))
        XCTAssertTrue(text.contains(
            "工作日偏负荷占比高约 25 个百分点"
            + "（工作日约占 50%、周末约占 25%）。"))
        XCTAssertTrue(text.contains("节假日与调休不识别"))
        XCTAssertTrue(text.contains("不判断哪边更好"))
    }

    func testRecoveryWeekdayWeekendShares() {
        let result = StressDeepeningPhase12.recoveryDayKindCalendar(
            days: fullDataset(), now: now, calendar: calendar)
        XCTAssertEqual(result.dayKinds.map(\.easeDays), [1, 2])
        XCTAssertEqual(result.dayKinds.map(\.strainDays), [2, 1])
        XCTAssertEqual(result.dayKinds.map(\.judgedDays), [4, 4])
        let text = result.textLines.joined(separator: "\n")
        // 工作日恢复 1/4=25%，周末恢复 2/4=50%。
        XCTAssertTrue(text.contains(
            "工作日（周一至周五）：恢复 1 天、偏负荷 2 天"
            + "（可判断 4 天，恢复约占 25%；窗口内该边 64 天）。"))
        XCTAssertTrue(text.contains(
            "周末（周六、周日）：恢复 2 天、偏负荷 1 天"
            + "（可判断 4 天，恢复约占 50%；窗口内该边 26 天）。"))
        XCTAssertTrue(text.contains(
            "周末恢复占比高约 25 个百分点"
            + "（工作日约占 25%、周末约占 50%）。"))
        XCTAssertTrue(text.contains("也不等于没有恢复"))
    }

    func testBoundariesDedupAndOutsideWindow() {
        // 窗口首日 9 月 19 日周六计入周末；12 月 13 日
        // 周日 23:59 为周末，12 月 14 日周一 0:00 为工作日；
        // 12 月 17 日同日两条只取最晚的恢复结论；
        // 9 月 18 日、今天与未来排除。
        let days = [at(9, 19, 8, .consistentStrain),
                    at(12, 13, 23, .consistentEase, minute: 59),
                    at(12, 14, 0, .consistentStrain),
                    at(12, 16, 0, .consistentStrain),
                    at(12, 17, 8, .consistentStrain),
                    at(12, 17, 20, .consistentEase),
                    at(9, 18, 8, .consistentEase),
                    at(12, 18, 8, .consistentStrain),
                    at(12, 19, 8, .consistentEase)]
        let strain = StressDeepeningPhase12.strainDayKindCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(strain.dayKinds.map(\.conclusionDays), [3, 2])
        XCTAssertEqual(strain.dayKinds.map(\.strainDays), [2, 1])
        XCTAssertEqual(strain.dayKinds.map(\.judgedDays), [3, 2])
        XCTAssertEqual(strain.outsideWindow, 3)
        XCTAssertTrue(strain.textLines.joined().contains(
            "工作日（周一至周五）：偏负荷 2 天（可判断 3 天，"
            + "约占 67%；窗口内该边 64 天）。"))
        let recovery = StressDeepeningPhase12.recoveryDayKindCalendar(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(recovery.dayKinds.map(\.easeDays), [1, 1])
        XCTAssertTrue(recovery.textLines.joined().contains(
            "周末（周六、周日）：恢复 1 天、偏负荷 1 天"
            + "（可判断 2 天，恢复约占 50%；窗口内该边 26 天）。"))
    }

    func testMissingSideAndEmptyState() {
        // 只有工作日可判断：周末占比为 nil，不报 0%，
        // 也不拿单边作比较。
        let weekdayOnly = StressDeepeningPhase12.strainDayKindCalendar(
            days: [at(12, 17, 8, .consistentStrain)],
            now: now, calendar: calendar)
        XCTAssertEqual(weekdayOnly.dayKinds.map(\.judgedDays), [1, 0])
        XCTAssertNil(weekdayOnly.dayKinds[1].strainSharePercent)
        let weekdayText = weekdayOnly.textLines.joined(separator: "\n")
        XCTAssertTrue(weekdayText.contains(
            "周末（周六、周日）：暂无可判断的逐日结论，"
            + "暂不能判断偏负荷占比"
            + "（没记录不等于那几天没有负荷）。"))
        XCTAssertTrue(weekdayText.contains(
            "只有一边有可判断记录，暂不能比较工作日与周末偏负荷占比"))
        // 空态与只有依据不足/无结论：占比为 nil，不报 0%。
        let empty = StressDeepeningPhase12.recoveryDayKindCalendar(
            days: [at(12, 17, 8, .insufficient),
                   at(12, 13, 8, nil)],
            now: now, calendar: calendar)
        XCTAssertEqual(empty.dayKinds.map(\.judgedDays), [0, 0])
        XCTAssertEqual(empty.dayKinds.map(\.unjudgedDays), [1, 1])
        XCTAssertNil(empty.dayKinds[0].easeSharePercent)
        XCTAssertTrue(empty.textLines.joined().contains(
            "还没有可判断的逐日结论，暂不能判断工作日"
            + "与周末恢复占比；没有记录不等于没有恢复。"))
    }
}
