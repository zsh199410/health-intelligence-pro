import XCTest
@testable import HealthCore

final class StressDeepeningPhase3Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func hour(_ day: Int, _ hour: Int, hr: Double? = nil,
                      steps: Double? = nil, energy: Double? = nil) -> StressHourInput {
        StressHourInput(hourStart: date(day, hour), hrvMedian: nil,
                        heartRateMedian: hr, steps: steps, activeEnergyKcal: energy)
    }

    private func resting(_ day: Int, _ hour: Int, _ hr: Double) -> StressHourInput {
        self.hour(day, hour, hr: hr, steps: 10, energy: 1)
    }

    // MARK: 时段分布

    func testPeriodPeakAfternoonWithActiveSeparated() {
        // 凌晨中位 55、上午 62、下午 72、晚上 64；峰值下午，比最低高 17。
        let hours = [
            resting(18, 1, 54), resting(18, 3, 56),
            resting(18, 8, 61), resting(18, 10, 63),
            resting(18, 14, 71), resting(18, 16, 73),
            resting(18, 20, 63), resting(18, 22, 65),
            // 下午活动时段心率 120：单列，不进静息中位数。
            hour(18, 15, hr: 120, steps: 3000, energy: 150)
        ]
        let result = StressPeriodDistribution.evaluate(hours: hours, calendar: calendar)
        XCTAssertEqual(result.periods.count, 4)
        XCTAssertEqual(result.periods[2].restingHeartRateMedian, 72)
        XCTAssertEqual(result.periods[2].activeHours, 1)
        XCTAssertEqual(result.peakPeriodName, "下午")
        XCTAssertEqual(result.peakMedian, 72)
        XCTAssertEqual(result.peakMinusTrough, 17)
        XCTAssertEqual(result.mostActivePeriodName, "下午")
        XCTAssertTrue(result.line.contains("负荷信号相对集中在这个时段"))
        XCTAssertTrue(result.line.contains("不等于压力来源"))
        XCTAssertTrue(result.line.contains("不计入静息对照"))
    }

    func testPeriodFlatNoObviousPeak() {
        // 四段中位 60/61/62/61，极差 2 < 5，不判集中。
        let hours = [
            resting(18, 1, 59), resting(18, 3, 61),
            resting(18, 8, 60), resting(18, 10, 62),
            resting(18, 14, 61), resting(18, 16, 63),
            resting(18, 20, 60), resting(18, 22, 62)
        ]
        let result = StressPeriodDistribution.evaluate(hours: hours, calendar: calendar)
        XCTAssertEqual(result.peakMinusTrough, 2)
        XCTAssertNil(result.mostActivePeriodName)
        XCTAssertTrue(result.line.contains("没看出明显集中的时段"))
        XCTAssertTrue(result.line.contains("没记录不等于没有活动"))
    }

    func testPeriodInsufficientRestingHours() {
        // 只有凌晨 2 个静息时段可比，其余无静息记录，不判断集中时段。
        let hours = [
            resting(18, 1, 54), resting(18, 3, 56),
            hour(18, 9, hr: 110, steps: 2000, energy: 100),
            hour(18, 15, hr: 115, steps: 2500, energy: 120)
        ]
        let result = StressPeriodDistribution.evaluate(hours: hours, calendar: calendar)
        XCTAssertNil(result.peakPeriodName)
        XCTAssertNil(result.peakMinusTrough)
        XCTAssertEqual(result.periods[1].restingHours, 0)
        XCTAssertNil(result.periods[1].restingHeartRateMedian)
        XCTAssertTrue(result.line.contains("暂不判断信号集中在哪个时段"))
        XCTAssertTrue(result.line.contains("上午无静息记录"))
    }

    // MARK: 恢复速度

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

    func testRecoverySpeedMedianOfTwoEpisodes() {
        // 第一段偏负荷次日平常（间隔 1 天）；第二段后隔不一致、无记录，
        // 第 3 天偏轻松（间隔 3 天）；中位数 2 天。
        let result = RecoverySpeed.evaluate(history: history(
            [.consistentStrain, .allTypical, .consistentEase,
             .consistentStrain, .consistentStrain, .mixed, nil, .consistentEase]))
        XCTAssertEqual(result.strainEpisodes, 2)
        XCTAssertEqual(result.recoveredEpisodes, 2)
        XCTAssertEqual(result.recoveryLags, [1, 3])
        XCTAssertEqual(result.medianLagDays, 2)
        XCTAssertEqual(result.pendingEpisodes, 0)
        XCTAssertTrue(result.line.contains("间隔分别为 1 天、3 天"))
        XCTAssertTrue(result.line.contains("中位数约 2 天"))
        XCTAssertTrue(result.line.contains("不是恢复分"))
    }

    func testRecoverySpeedPendingCurrentStreak() {
        // 一段已恢复（间隔 1 天）+ 窗口末尾连续偏负荷 3 天未缓过来。
        let result = RecoverySpeed.evaluate(history: history(
            [.consistentStrain, .consistentEase, .allTypical,
             .consistentStrain, .consistentStrain, .consistentStrain]))
        XCTAssertEqual(result.strainEpisodes, 2)
        XCTAssertEqual(result.recoveredEpisodes, 1)
        XCTAssertNil(result.medianLagDays)
        XCTAssertEqual(result.pendingEpisodes, 1)
        XCTAssertEqual(result.currentStrainStreak, 3)
        XCTAssertTrue(result.line.contains("先不算中位数"))
        XCTAssertTrue(result.line.contains("当前已连续偏负荷 3 天"))
        XCTAssertTrue(result.line.contains("这不是诊断"))
    }

    func testRecoverySpeedNoStrainEpisodes() {
        let result = RecoverySpeed.evaluate(history: history(
            [.consistentEase, .allTypical, nil, .mixed]))
        XCTAssertEqual(result.strainEpisodes, 0)
        XCTAssertEqual(result.recoveredEpisodes, 0)
        XCTAssertTrue(result.line.contains("谈不上恢复快慢"))
        XCTAssertTrue(result.line.contains("不等于恢复能力好"))
    }

    func testRecoverySpeedStrainInterruptedByNewStrain() {
        // 第一段后只有不一致就又偏负荷：第一段记未缓过来、不进间隔；
        // 第二段次日平常，间隔 1 天。
        let result = RecoverySpeed.evaluate(history: history(
            [.consistentStrain, .mixed, .consistentStrain, .allTypical]))
        XCTAssertEqual(result.strainEpisodes, 2)
        XCTAssertEqual(result.recoveredEpisodes, 1)
        XCTAssertEqual(result.recoveryLags, [1])
        XCTAssertEqual(result.pendingEpisodes, 1)
    }
}
