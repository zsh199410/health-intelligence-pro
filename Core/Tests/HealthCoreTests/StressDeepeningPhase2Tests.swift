import XCTest
@testable import HealthCore

final class StressDeepeningPhase2Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func history(_ verdicts: [RecoveryComposition.Verdict?]) -> RecoveryHistory.Result {
        let days = verdicts.enumerated().map { index, verdict in
            RecoveryHistory.Day(date: date(3 + index), verdict: verdict,
                                judgedCount: verdict == nil ? 0 : 3)
        }
        var streak = 0
        for verdict in verdicts.reversed() {
            guard verdict == .consistentStrain else { break }
            streak += 1
        }
        func count(_ verdict: RecoveryComposition.Verdict) -> Int {
            verdicts.filter { $0 == verdict }.count
        }
        return RecoveryHistory.Result(
            days: days, strainDays: count(.consistentStrain),
            easeDays: count(.consistentEase), mixedDays: count(.mixed),
            typicalDays: count(.allTypical),
            insufficientDays: count(.insufficient),
            noRecordDays: verdicts.filter { $0 == nil }.count,
            currentStrainStreak: streak)
    }

    // MARK: 恢复债务

    func testDebtAccumulatingStreak() {
        // 可判断 7 天、偏负荷 3 天约占 43%、连续 3 天、距偏轻松 6 天。
        let result = RecoveryDebt.evaluate(history: history(
            [.consistentEase, .allTypical, .allTypical, .allTypical,
             .consistentStrain, .consistentStrain, .consistentStrain]))
        XCTAssertEqual(result.level, .accumulating)
        XCTAssertEqual(result.judgedDays, 7)
        XCTAssertEqual(result.strainSharePercent, 43)
        XCTAssertEqual(result.longestStrainStreak, 3)
        XCTAssertEqual(result.daysSinceEase, 6)
        XCTAssertTrue(result.line.contains("约占 43%"))
        XCTAssertTrue(result.line.contains("距上次偏轻松已 6 天"))
        XCTAssertTrue(result.line.contains("偏负荷在累积"))
        XCTAssertTrue(result.line.contains("不是恢复分"))
    }

    func testDebtWatchNoEaseInWindow() {
        // 可判断 5 天、偏负荷 2 天约占 40%、无连续、窗口内无偏轻松。
        let result = RecoveryDebt.evaluate(history: history(
            [.consistentStrain, .allTypical, .consistentStrain,
             .allTypical, .allTypical]))
        XCTAssertEqual(result.level, .watch)
        XCTAssertEqual(result.strainSharePercent, 40)
        XCTAssertEqual(result.longestStrainStreak, 1)
        XCTAssertNil(result.daysSinceEase)
        XCTAssertTrue(result.line.contains("窗口内还没有出现信号一致偏轻松"))
        XCTAssertTrue(result.line.contains("偏负荷略占上风"))
    }

    func testDebtBalancedEaseToday() {
        // 可判断 6 天、偏负荷 1 天约占 17%、今天偏轻松。
        let result = RecoveryDebt.evaluate(history: history(
            [.consistentEase, .consistentStrain, .consistentEase,
             .allTypical, .allTypical, .consistentEase]))
        XCTAssertEqual(result.level, .balanced)
        XCTAssertEqual(result.strainSharePercent, 17)
        XCTAssertEqual(result.daysSinceEase, 0)
        XCTAssertTrue(result.line.contains("今天信号一致偏轻松"))
        XCTAssertTrue(result.line.contains("偏负荷没有占上风"))
    }

    func testDebtInsufficientJudgedDays() {
        let result = RecoveryDebt.evaluate(history: history(
            [.consistentStrain, .consistentStrain, .insufficient, nil]))
        XCTAssertEqual(result.level, .insufficient)
        XCTAssertEqual(result.judgedDays, 2)
        XCTAssertEqual(result.longestStrainStreak, 2)
        XCTAssertTrue(result.line.contains("暂不谈累积"))
        XCTAssertTrue(result.line.contains("不等于恢复得好"))
    }

    func testDebtGapBreaksLongestStreak() {
        // 无记录日中断连续：最长 2 天不跨缺口拼接；偏负荷 3/6 约占 50%。
        let result = RecoveryDebt.evaluate(history: history(
            [.consistentStrain, .consistentStrain, nil, .consistentStrain,
             .allTypical, .allTypical, .allTypical]))
        XCTAssertEqual(result.longestStrainStreak, 2)
        XCTAssertEqual(result.currentStrainStreak, 0)
        XCTAssertEqual(result.strainSharePercent, 50)
        XCTAssertEqual(result.level, .watch)
    }

    // MARK: 昼夜节律提示

    private func hour(_ day: Int, _ hour: Int, hrv: Double? = nil, hr: Double? = nil,
                      steps: Double? = nil, energy: Double? = nil) -> StressHourInput {
        StressHourInput(hourStart: date(day, hour), hrvMedian: hrv,
                        heartRateMedian: hr, steps: steps, activeEnergyKcal: energy)
    }

    func testCircadianExpectedWithLateNightActivity() {
        let hours = [
            hour(15, 23, hrv: 70, hr: 52, steps: 0, energy: 0),
            hour(16, 1, hrv: 80, hr: 54, steps: 10, energy: 1),
            hour(16, 3, hrv: 90, hr: 56, steps: 0, energy: 0),
            hour(16, 9, hrv: 40, hr: 62, steps: 50, energy: 5),
            hour(16, 13, hrv: 50, hr: 64, steps: 20, energy: 2),
            hour(16, 18, hrv: 60, hr: 66, steps: 80, energy: 10),
            // 深夜活动时段：不进静息对照，但计入深夜活动。
            hour(16, 23, steps: 2000, energy: 120)
        ]
        let result = CircadianRhythmHint.evaluate(hours: hours, calendar: calendar)
        XCTAssertEqual(result.heartRatePattern, .expected)
        XCTAssertEqual(result.hrvPattern, .expected)
        XCTAssertEqual(result.lateNightActiveHours, 1)
        XCTAssertEqual(result.lateNightRecordedHours, 4)
        XCTAssertTrue(result.line.contains("夜间静息心率低于日间"))
        XCTAssertTrue(result.line.contains("有 1 个活动时段"))
        XCTAssertTrue(result.line.contains("不是节律诊断"))
    }

    func testCircadianReversedHeartRateFlatHRV() {
        // 夜间静息中位数 68、日间 62，差 -6 反向；HRV 夜间 52、日间 54，差 -2 平。
        let hours = [
            hour(15, 23, hrv: 50, hr: 66, steps: 0, energy: 0),
            hour(16, 1, hrv: 52, hr: 68, steps: 0, energy: 0),
            hour(16, 3, hrv: 54, hr: 70, steps: 0, energy: 0),
            hour(16, 9, hrv: 52, hr: 60, steps: 0, energy: 0),
            hour(16, 13, hrv: 54, hr: 62, steps: 0, energy: 0),
            hour(16, 18, hrv: 56, hr: 64, steps: 0, energy: 0)
        ]
        let result = CircadianRhythmHint.evaluate(hours: hours, calendar: calendar)
        XCTAssertEqual(result.heartRatePattern, .reversed)
        XCTAssertEqual(result.hrvPattern, .flat)
        XCTAssertEqual(result.lateNightActiveHours, 0)
        XCTAssertEqual(result.lateNightRecordedHours, 3)
        XCTAssertTrue(result.line.contains("夜间静息心率反而高于日间"))
        XCTAssertTrue(result.line.contains("HRV 日夜差很小"))
        XCTAssertTrue(result.line.contains("都安静"))
    }

    func testCircadianEmptyInsufficient() {
        let result = CircadianRhythmHint.evaluate(hours: [], calendar: calendar)
        XCTAssertEqual(result.heartRatePattern, .insufficient)
        XCTAssertEqual(result.hrvPattern, .insufficient)
        XCTAssertEqual(result.lateNightRecordedHours, 0)
        XCTAssertTrue(result.line.contains("暂不判断"))
        XCTAssertTrue(result.line.contains("不等于已经入睡"))
    }
}
