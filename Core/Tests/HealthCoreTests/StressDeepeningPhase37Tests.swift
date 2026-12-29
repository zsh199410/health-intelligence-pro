import XCTest
@testable import HealthCore

final class StressDeepeningPhase37Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18 12:00（Python 已核）；
    /// 近154个完整日为 2026 年 7 月 17 日至 12 月 17 日，
    /// 此前154个完整日为 2 月 13 日至 7 月 16 日，
    /// 今天不进窗口。
    private var now: Date {
        calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 18, hour: 12))!
    }

    /// 辅助函数无默认参数，调用逐项显式传全（145 教训）。
    private func at(_ year: Int, _ month: Int, _ dayOfMonth: Int,
                    _ hour: Int, _ minute: Int,
                    _ verdict: RecoveryComposition.Verdict?)
        -> RecoveryHistory.Day {
        RecoveryHistory.Day(
            date: calendar.date(from: DateComponents(
                year: year, month: month, day: dayOfMonth,
                hour: hour, minute: minute))!,
            verdict: verdict, judgedCount: 3)
    }

    func testDistributionRolling154SharesAndDifference() {
        // 近154天：偏负荷、恢复、平常各 1 天，可判断 3 天
        // （恢复日也计可判断天数），偏负荷约占 33%；
        // 另有依据不足 1 天不进分母。此前154天：偏负荷 2、
        // 恢复 2、平常 2、不一致 1，可判断 7 天，偏负荷
        // 约占 29%。相差用未四舍五入占比：33.33-28.57
        // 约高 4.8 个百分点（不是四舍五入后的 33-29）。
        let days = [at(2026, 12, 5, 8, 0, .consistentStrain),
                    at(2026, 12, 7, 8, 0, .consistentEase),
                    at(2026, 12, 9, 8, 0, .allTypical),
                    at(2026, 12, 11, 8, 0, .insufficient),
                    at(2026, 7, 10, 8, 0, .consistentStrain),
                    at(2026, 7, 11, 8, 0, .consistentStrain),
                    at(2026, 7, 12, 8, 0, .consistentEase),
                    at(2026, 7, 13, 8, 0, .consistentEase),
                    at(2026, 7, 14, 8, 0, .allTypical),
                    at(2026, 7, 15, 8, 0, .allTypical),
                    at(2026, 7, 16, 8, 0, .mixed)]
        let result = StressDeepeningPhase37.distributionRolling154(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label),
                       ["近154天", "此前154天"])
        XCTAssertEqual(result.segments.map(\.conclusionDays), [4, 7])
        XCTAssertEqual(result.segments.map(\.strainDays), [1, 2])
        XCTAssertEqual(result.segments.map(\.easeDays), [1, 2])
        XCTAssertEqual(result.segments.map(\.judgedDays), [3, 7])
        XCTAssertEqual(result.segments.map(\.unjudgedDays), [1, 0])
        XCTAssertEqual(result.outsideWindow, 0)
        XCTAssertEqual(result.todayCount, 0)
        XCTAssertEqual(result.futureCount, 0)
        let text = result.textLines.joined(separator: "\n")
        XCTAssertEqual(result.segments.map(\.typicalDays), [1, 2])
        XCTAssertEqual(result.segments.map(\.mixedDays), [0, 1])
        XCTAssertTrue(text.contains(
            "近154天：偏负荷 1 天（约占 33%）、恢复 1 天、"
            + "平常 1 天、不一致 0 天（可判断 3 天）。"))
        XCTAssertTrue(text.contains(
            "此前154天：偏负荷 2 天（约占 29%）、恢复 2 天、"
            + "平常 2 天、不一致 1 天（可判断 7 天）。"))
        XCTAssertTrue(text.contains(
            "近154天偏负荷占比比此前154天高约 4.8 个百分点。"))
        XCTAssertTrue(text.contains(
            "两段可判断天数不同，记录少的一段占比"
            + "易被单日结论左右。"))
        XCTAssertTrue(text.contains("不是按自然周切分"))
        XCTAssertTrue(text.contains("154天窗约二十二周、"
            + "比147天稍稳、比30天记录更多但更不贴近最近，"
            + "占比仍可能被连续十九二十周的结论左右，只看个大概"))
        XCTAssertTrue(text.contains("不判断哪段更好"))
    }

    func testRecoveryRolling154SharesAndDifference() {
        // 近154天：恢复 3、偏负荷 1，可判断 4 天，恢复
        // 约占 75%；此前154天：恢复 1、偏负荷 3，可判断
        // 4 天，恢复约占 25%；相差高 50.0 个百分点，
        // 两段可判断天数相同，不出现天数不同提示。
        let days = [at(2026, 10, 23, 8, 0, .consistentEase),
                    at(2026, 12, 7, 8, 0, .consistentEase),
                    at(2026, 12, 10, 8, 0, .consistentEase),
                    at(2026, 12, 13, 8, 0, .consistentStrain),
                    at(2026, 7, 13, 8, 0, .consistentEase),
                    at(2026, 7, 14, 8, 0, .consistentStrain),
                    at(2026, 7, 15, 8, 0, .consistentStrain),
                    at(2026, 7, 16, 8, 0, .consistentStrain)]
        let result = StressDeepeningPhase37.recoveryRolling154(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.easeDays), [3, 1])
        XCTAssertEqual(result.segments.map(\.strainDays), [1, 3])
        XCTAssertEqual(result.segments.map(\.judgedDays), [4, 4])
        let text = result.textLines.joined(separator: "\n")
        XCTAssertTrue(text.contains(
            "近154天：恢复 3 天、偏负荷 1 天（可判断 4 天，"
            + "恢复约占 75%）。"))
        XCTAssertTrue(text.contains(
            "此前154天：恢复 1 天、偏负荷 3 天（可判断 4 天，"
            + "恢复约占 25%）。"))
        XCTAssertTrue(text.contains(
            "近154天恢复占比比此前154天高约 50.0 个百分点。"))
        XCTAssertFalse(text.contains("两段可判断天数不同"))
        XCTAssertTrue(text.contains("也不等于没有恢复"))
        XCTAssertTrue(text.contains("154天窗约二十二周、比147天稍稳、"
            + "比30天记录更多但更不贴近最近，占比仍可能被"
            + "连续十九二十周的结论左右，只看个大概"))
    }

    func testBoundariesDedupAndExcluded() {
        // 2 月 12 日 23:59 在窗口之前；2 月 13 日零点为
        // 此前段首日，7 月 16 日 23:59 为此前段末日；
        // 7 月 17 日零点为近段首日；12 月 17 日同日两条
        // 只取最晚的恢复结论；今天 08:00 单列，今天
        // 13:00 在 now 之后算未来。
        let days = [at(2026, 2, 12, 23, 59, .consistentStrain),
                    at(2026, 2, 13, 0, 0, .consistentStrain),
                    at(2026, 7, 16, 23, 59, .consistentEase),
                    at(2026, 7, 17, 0, 0, .consistentStrain),
                    at(2026, 12, 17, 8, 0, .consistentStrain),
                    at(2026, 12, 17, 20, 0, .consistentEase),
                    at(2026, 12, 18, 8, 0, .consistentStrain),
                    at(2026, 12, 18, 13, 0, .consistentEase)]
        let distribution = StressDeepeningPhase37.distributionRolling154(
            days: days, now: now, calendar: calendar)
        XCTAssertEqual(distribution.segments.map(\.conclusionDays), [2, 2])
        XCTAssertEqual(distribution.segments.map(\.strainDays), [1, 1])
        XCTAssertEqual(distribution.segments.map(\.easeDays), [1, 1])
        XCTAssertEqual(distribution.segments.map(\.judgedDays), [2, 2])
        XCTAssertEqual(distribution.outsideWindow, 1)
        XCTAssertEqual(distribution.todayCount, 1)
        XCTAssertEqual(distribution.futureCount, 1)
        let text = distribution.textLines.joined(separator: "\n")
        XCTAssertTrue(text.contains(
            "两段偏负荷占比相同（约占 50%）。"))
        XCTAssertTrue(text.contains(
            "另有 1 条逐日结论在近308天窗口之前；"
            + "有 1 条是今天的结论（今天还没过完，不进对照）；"
            + "有 1 条结论时间在未来（多半是设备时间问题），"
            + "未计入。"))
        let recovery = StressDeepeningPhase37.recoveryRolling154(
            days: days, now: now, calendar: calendar)
        XCTAssertTrue(recovery.textLines.joined().contains(
            "两段恢复占比相同（约占 50%）。"))
    }

    func testSingleSegmentAndEmptyState() {
        // 只有近154天可判断、此前154天只有依据不足：
        // 此前段占比为 nil 不填零，两段不能对照不报相差。
        let recentOnly = StressDeepeningPhase37.distributionRolling154(
            days: [at(2026, 12, 15, 8, 0, .consistentStrain),
                   at(2026, 7, 16, 8, 0, .insufficient)],
            now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.judgedDays), [1, 0])
        XCTAssertEqual(recentOnly.segments.map(\.unjudgedDays),
                       [0, 1])
        XCTAssertNil(recentOnly.segments[1].strainSharePercent)
        let recentText = recentOnly.textLines.joined(
            separator: "\n")
        XCTAssertTrue(recentText.contains(
            "此前154天：暂无可判断的逐日结论，暂不能判断"
            + "逐日结论分布（没记录不等于那段没有负荷，"
            + "也不等于正常）。"))
        XCTAssertTrue(recentText.contains(
            "此前154天暂无可判断记录，两段不能对照偏负荷占比，"
            + "不报相差；没记录不等于那段没有负荷，"
            + "也不等于正常。"))
        XCTAssertFalse(recentText.contains("个百分点"))
        // 空态：两段占比均为 nil，不报 0%，不能对照。
        let empty = StressDeepeningPhase37.recoveryRolling154(
            days: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.judgedDays), [0, 0])
        XCTAssertNil(empty.segments[0].easeSharePercent)
        XCTAssertNil(empty.segments[1].easeSharePercent)
        let emptyText = empty.textLines.joined(separator: "\n")
        XCTAssertTrue(emptyText.contains(
            "近154天、此前154天暂无可判断记录，两段不能对照"
            + "恢复占比，不报相差；没记录不等于那段没有恢复，"
            + "也不等于正常。"))
        XCTAssertFalse(emptyText.contains("约占 0%"))
    }
}
