import XCTest
@testable import HealthCore

final class StressRecoveryInsightsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func hour(_ day: Int, _ hour: Int, hrv: Double? = nil, hr: Double? = nil,
                      steps: Double? = nil, energy: Double? = nil) -> StressHourInput {
        StressHourInput(hourStart: date(12, day, hour), hrvMedian: hrv,
                        heartRateMedian: hr, steps: steps, activeEnergyKcal: energy)
    }

    // MARK: 日夜分布

    func testDayNightRestingOnlyAndHRV() {
        let hours = [
            hour(15, 23, hrv: 70, hr: 52, steps: 0, energy: 0),
            hour(16, 1, hrv: 80, hr: 54, steps: 10, energy: 1),
            hour(16, 3, hrv: 90, hr: 56, steps: 0, energy: 0),
            hour(16, 9, hrv: 40, hr: 62, steps: 50, energy: 5),
            hour(16, 13, hrv: 50, hr: 64, steps: 20, energy: 2),
            hour(16, 18, hrv: 60, hr: 66, steps: 80, energy: 10),
            // 活动时段心率 110 不进静息对照；步数未知时段也不判定静息。
            hour(16, 15, hr: 110, steps: 2000, energy: 120),
            hour(16, 20, hr: 100)
        ]
        let result = DayNightDistribution.evaluate(hours: hours, calendar: calendar)
        XCTAssertEqual(result.nightRestingHeartRate, 54)
        XCTAssertEqual(result.dayRestingHeartRate, 64)
        XCTAssertEqual(result.heartRateDayMinusNight, 10)
        XCTAssertEqual(result.nightHRV, 80)
        XCTAssertEqual(result.dayHRV, 50)
        XCTAssertEqual(result.hrvNightMinusDay, 30)
        XCTAssertTrue(result.line.contains("日间比夜间高 10 次/分"))
        XCTAssertTrue(result.line.contains("夜间比日间高 30 毫秒"))
    }

    func testDayNightInsufficientSamplesNoComparison() {
        let hours = [
            hour(16, 2, hrv: 80, hr: 54, steps: 0, energy: 0),
            hour(16, 10, hrv: 50, hr: 64, steps: 0, energy: 0)
        ]
        let result = DayNightDistribution.evaluate(hours: hours, calendar: calendar)
        XCTAssertNil(result.heartRateDayMinusNight)
        XCTAssertNil(result.hrvNightMinusDay)
        XCTAssertTrue(result.line.contains("样本不足"))
        XCTAssertTrue(result.line.contains("暂不比较"))
    }

    func testDayNightEmptyNoZeros() {
        let result = DayNightDistribution.evaluate(hours: [], calendar: calendar)
        XCTAssertNil(result.nightRestingHeartRate)
        XCTAssertNil(result.dayHRV)
        XCTAssertEqual(result.nightRestingHours, 0)
        XCTAssertTrue(result.line.contains("无记录时段不补零"))
    }

    // MARK: HRV 周趋势与睡眠关联

    func testHRVWeeklyTrendRecentVsPrior() {
        // now 12-16：最近7天 12-10…16 HRV 60，此前7天 12-3…9 HRV 50。
        var points: [TrendPoint] = []
        for day in 3...9 { points.append(TrendPoint(recordedAt: date(12, day), value: 50)) }
        for day in 10...16 { points.append(TrendPoint(recordedAt: date(12, day), value: 60)) }
        let result = HRVWeeklyTrend.evaluate(hrv: points, sleepMinutes: [],
                                             now: date(12, 16, 20), calendar: calendar)
        XCTAssertEqual(result.weeks[0].median, 60)
        XCTAssertEqual(result.weeks[0].recordedDays, 7)
        XCTAssertEqual(result.weeks[1].median, 50)
        XCTAssertEqual(result.recentVsPriorPercent ?? 0, 0.2, accuracy: 0.0001)
        XCTAssertTrue(result.trendLine.contains("高约 20%"))
        XCTAssertTrue(result.sleepLine.contains("样本不足"))
    }

    func testHRVWeeklyTrendInsufficientDays() {
        let points = [TrendPoint(recordedAt: date(12, 16), value: 60),
                      TrendPoint(recordedAt: date(12, 15), value: 62)]
        let result = HRVWeeklyTrend.evaluate(hrv: points, sleepMinutes: [],
                                             now: date(12, 16, 20), calendar: calendar)
        XCTAssertNil(result.recentVsPriorPercent)
        XCTAssertTrue(result.trendLine.contains("暂不判断升降"))
    }

    func testSleepHRVAssociation() {
        // 10 对：睡眠 360…540（步长20，中位数450），睡得久组 HRV 70…78，
        // 睡得短组 HRV 50…58，中位数 74 vs 54。
        var hrv: [TrendPoint] = []
        var sleep: [TrendPoint] = []
        let sleeps = [360.0, 380, 400, 420, 440, 460, 480, 500, 520, 540]
        let hrvs = [50.0, 52, 54, 56, 58, 70, 72, 74, 76, 78]
        for index in 0..<10 {
            hrv.append(TrendPoint(recordedAt: date(12, 7 + index), value: hrvs[index]))
            sleep.append(TrendPoint(recordedAt: date(12, 7 + index), value: sleeps[index]))
        }
        let result = HRVWeeklyTrend.evaluate(hrv: hrv, sleepMinutes: sleep,
                                             now: date(12, 16, 20), calendar: calendar)
        XCTAssertEqual(result.sleepPairCount, 10)
        XCTAssertEqual(result.sleepMedianMinutes, 450)
        XCTAssertEqual(result.hrvAfterLongerSleep, 74)
        XCTAssertEqual(result.hrvAfterShorterSleep, 54)
        XCTAssertTrue(result.sleepLine.contains("高约 20 毫秒"))
        XCTAssertTrue(result.sleepLine.contains("不代表因果"))
    }

    // MARK: 恢复依据历史

    private func historySeries(strainDays: Set<Int>, gapDay: Int? = nil)
        -> (hrv: [TrendPoint], rhr: [TrendPoint], sleep: [TrendPoint]) {
        var hrv: [TrendPoint] = []
        var rhr: [TrendPoint] = []
        var sleep: [TrendPoint] = []
        // 11-01…12-16 每日正午一点；基线恒定 HRV60/静息60/睡眠420。
        var day = date(11, 1)
        while day <= date(12, 16) {
            let components = calendar.dateComponents([.month, .day], from: day)
            let isGap = components.month == 12 && components.day == gapDay
            if !isGap {
                let strain = components.month == 12
                    && strainDays.contains(components.day ?? 0)
                hrv.append(TrendPoint(recordedAt: day, value: strain ? 40 : 60))
                rhr.append(TrendPoint(recordedAt: day, value: strain ? 75 : 60))
                sleep.append(TrendPoint(recordedAt: day, value: strain ? 360 : 420))
            }
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        return (hrv, rhr, sleep)
    }

    func testRecoveryHistoryStrainStreakAndGap() {
        let series = historySeries(strainDays: [15, 16], gapDay: 10)
        let result = RecoveryHistory.evaluate(
            hrvSDNN: series.hrv, restingHeartRate: series.rhr,
            sleepMinutes: series.sleep, now: date(12, 16, 20), calendar: calendar)
        XCTAssertEqual(result.days.count, 14)
        XCTAssertEqual(result.strainDays, 2)
        XCTAssertEqual(result.noRecordDays, 1)
        XCTAssertEqual(result.typicalDays, 11)
        XCTAssertEqual(result.currentStrainStreak, 2)
        XCTAssertTrue(result.line.contains("连续 2 天信号一致偏负荷"))
        XCTAssertTrue(result.line.contains("不是恢复分"))
    }

    func testRecoveryHistoryGapBreaksStreak() {
        // 12-15 无记录，12-16 偏负荷：连续只算 1 天，不跨缺口拼接。
        let series = historySeries(strainDays: [16], gapDay: 15)
        let result = RecoveryHistory.evaluate(
            hrvSDNN: series.hrv, restingHeartRate: series.rhr,
            sleepMinutes: series.sleep, now: date(12, 16, 20), calendar: calendar)
        XCTAssertEqual(result.strainDays, 1)
        XCTAssertEqual(result.currentStrainStreak, 1)
        XCTAssertFalse(result.line.contains("连续"))
    }

    func testRecoveryHistoryInsufficientBaseline() {
        let points = (14...16).map { TrendPoint(recordedAt: date(12, $0), value: 60) }
        let result = RecoveryHistory.evaluate(
            hrvSDNN: points, restingHeartRate: points, sleepMinutes: points,
            now: date(12, 16, 20), calendar: calendar)
        XCTAssertEqual(result.insufficientDays, 3)
        XCTAssertEqual(result.noRecordDays, 11)
        XCTAssertTrue(result.line.contains("没有一天能判断一致性"))
    }
}
