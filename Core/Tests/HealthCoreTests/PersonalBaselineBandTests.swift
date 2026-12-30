import XCTest
@testable import HealthCore

final class PersonalBaselineBandTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(day: Int, hour: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func points(_ values: [Double], startingDay: Int = 1) -> [TrendPoint] {
        values.enumerated().map {
            TrendPoint(recordedAt: date(day: startingDay + $0.offset), value: $0.element)
        }
    }

    /// 14 天基线 40,42,…,66：中位数 53，P25=46.5，P75=59.5（线性插值）。
    private var hrvBaseline: [Double] { (0..<14).map { 40 + Double($0) * 2 } }

    func testPercentileLinearInterpolation() {
        XCTAssertEqual(PersonalBaselineBand.percentile([1, 2, 3, 4], 0.25)!, 1.75, accuracy: 0.001)
        XCTAssertEqual(PersonalBaselineBand.percentile([1, 2, 3, 4], 0.5)!, 2.5, accuracy: 0.001)
        XCTAssertNil(PersonalBaselineBand.percentile([], 0.5))
    }

    func testBelowTypicalRangeWithRankAndWording() {
        let all = points(hrvBaseline) + points([38], startingDay: 15)
        let result = PersonalBaselineBand.evaluate(points: all, now: date(day: 15, hour: 12),
                                                   calendar: calendar)
        XCTAssertEqual(result.position, .belowTypical)
        XCTAssertEqual(result.baselineDays, 14)
        XCTAssertEqual(result.baselineMedian!, 53, accuracy: 0.001)
        XCTAssertEqual(result.typicalLow!, 46.5, accuracy: 0.001)
        XCTAssertEqual(result.typicalHigh!, 59.5, accuracy: 0.001)
        XCTAssertEqual(result.percentileRank!, 0, accuracy: 0.001)
        XCTAssertEqual(result.consecutiveDaysOutside, 1)
        XCTAssertEqual(result.currentAgeDays, 0)
        let line = PersonalBaselineBand.line(name: "HRV SDNN", result: result, unit: "毫秒")
        XCTAssertTrue(line.contains("最近一天 38 毫秒"))
        // line() renders the range as render(low)–render(high) and render
        // appends the unit each time: "47 毫秒–60 毫秒" (46.5/59.5, halfUp).
        XCTAssertTrue(line.contains("自己平常范围 47 毫秒–60 毫秒"))
        XCTAssertTrue(line.contains("此前 14 天每日值的中间一半，中位数 53 毫秒"))
        XCTAssertTrue(line.contains("低于平常范围，高于此前 0% 的日子"))
    }

    func testWithinAndAboveTypicalRange() {
        let within = PersonalBaselineBand.evaluate(
            points: points(hrvBaseline) + points([53], startingDay: 15),
            now: date(day: 15, hour: 12), calendar: calendar)
        XCTAssertEqual(within.position, .withinTypical)
        XCTAssertEqual(within.percentileRank!, 50, accuracy: 0.001)
        XCTAssertEqual(within.consecutiveDaysOutside, 0)

        let above = PersonalBaselineBand.evaluate(
            points: points(hrvBaseline) + points([70], startingDay: 15),
            now: date(day: 15, hour: 12), calendar: calendar)
        XCTAssertEqual(above.position, .aboveTypical)
        XCTAssertEqual(above.percentileRank!, 100, accuracy: 0.001)
    }

    func testConsecutiveDaysOutsideAndGapBreaksStreak() {
        // 基线 12 天 60 + 第 13、14 天 40（P25=60），第 15 天 40：连续 3 天在范围外。
        let streak = PersonalBaselineBand.evaluate(
            points: points(Array(repeating: 60.0, count: 12) + [40, 40, 40]),
            now: date(day: 15, hour: 12), calendar: calendar)
        XCTAssertEqual(streak.position, .belowTypical)
        XCTAssertEqual(streak.consecutiveDaysOutside, 3)
        let line = PersonalBaselineBand.line(name: "HRV SDNN", result: streak, unit: "毫秒")
        XCTAssertTrue(line.contains("已连续 3 天在平常范围外"))

        // 第 14 天缺测：第 13 天的偏离不能跨缺口与第 15 天拼接。
        let gapped = points(Array(repeating: 60.0, count: 12) + [40])
            + points([40], startingDay: 15)
        let result = PersonalBaselineBand.evaluate(points: gapped,
                                                   now: date(day: 15, hour: 12),
                                                   calendar: calendar)
        XCTAssertEqual(result.consecutiveDaysOutside, 1)
    }

    func testInsufficientBaselineAndNoDataNamed() {
        let few = PersonalBaselineBand.evaluate(
            points: points([50, 52, 54, 56, 58, 60]),
            now: date(day: 6, hour: 12), calendar: calendar)
        XCTAssertEqual(few.position, .insufficient)
        XCTAssertEqual(few.baselineDays, 5)
        XCTAssertNil(few.typicalLow)
        let line = PersonalBaselineBand.line(name: "HRV SDNN", result: few, unit: "毫秒")
        XCTAssertTrue(line.contains("此前基线需至少 7 天（现有 5 天）"))
        XCTAssertTrue(line.contains("暂不判断位置"))

        let empty = PersonalBaselineBand.evaluate(points: [], now: date(day: 15),
                                                  calendar: calendar)
        XCTAssertNil(empty.currentValue)
        XCTAssertTrue(PersonalBaselineBand.line(name: "HRV SDNN", result: empty, unit: "毫秒")
            .contains("近30天暂无记录"))
    }

    func testStaleCurrentDayNotPresentedAsToday() {
        let all = points(hrvBaseline) + points([38], startingDay: 15)
        let result = PersonalBaselineBand.evaluate(points: all, now: date(day: 20, hour: 12),
                                                   calendar: calendar)
        XCTAssertEqual(result.currentAgeDays, 5)
        let line = PersonalBaselineBand.line(name: "HRV SDNN", result: result, unit: "毫秒")
        XCTAssertTrue(line.contains("最近记录是 5 天前，不代表今天"))
    }

    // MARK: - 恢复依据构成

    private var restingBaseline: [Double] { (0..<14).map { 55 + Double($0) } }
    private var sleepBaseline: [Double] { (0..<14).map { 400 + Double($0) * 10 } }

    func testRecoveryConsistentStrain() {
        let result = RecoveryComposition.evaluate(
            hrvSDNN: points(hrvBaseline) + points([38], startingDay: 15),
            restingHeartRate: points(restingBaseline) + points([72], startingDay: 15),
            sleepMinutes: points(sleepBaseline) + points([380], startingDay: 15),
            now: date(day: 15, hour: 12), calendar: calendar)
        XCTAssertEqual(result.verdict, .consistentStrain)
        XCTAssertEqual(result.directionalCount, 3)
        XCTAssertEqual(result.judgedCount, 3)
        XCTAssertTrue(result.summaryLine.contains("3 项信号一致往负荷偏高推"))
        XCTAssertTrue(result.summaryLine.contains("不是恢复分"))
        XCTAssertTrue(result.factors[2].detail.contains("最近一天 6小时20分钟"))
    }

    func testRecoveryMixedSignals() {
        let result = RecoveryComposition.evaluate(
            hrvSDNN: points(hrvBaseline) + points([38], startingDay: 15),
            restingHeartRate: points(restingBaseline) + points([50], startingDay: 15),
            sleepMinutes: points(sleepBaseline) + points([465], startingDay: 15),
            now: date(day: 15, hour: 12), calendar: calendar)
        XCTAssertEqual(result.verdict, .mixed)
        XCTAssertEqual(result.factors.map(\.push), [.strain, .ease, .neutral])
        XCTAssertTrue(result.summaryLine.contains("信号不一致"))
    }

    func testRecoveryAllTypicalAndInsufficient() {
        let typical = RecoveryComposition.evaluate(
            hrvSDNN: points(hrvBaseline) + points([53], startingDay: 15),
            restingHeartRate: points(restingBaseline) + points([61], startingDay: 15),
            sleepMinutes: [],
            now: date(day: 15, hour: 12), calendar: calendar)
        XCTAssertEqual(typical.verdict, .allTypical)
        XCTAssertEqual(typical.judgedCount, 2)
        XCTAssertEqual(typical.factors[2].push, .unknown)

        let insufficient = RecoveryComposition.evaluate(
            hrvSDNN: points(hrvBaseline) + points([38], startingDay: 15),
            restingHeartRate: [], sleepMinutes: [],
            now: date(day: 15, hour: 12), calendar: calendar)
        XCTAssertEqual(insufficient.verdict, .insufficient)
        XCTAssertTrue(insufficient.summaryLine.contains("只有 1 项能和自己的平常范围比"))
    }

    func testLongSleepIsNeutralNotEase() {
        let result = RecoveryComposition.evaluate(
            hrvSDNN: points(hrvBaseline) + points([38], startingDay: 15),
            restingHeartRate: points(restingBaseline) + points([61], startingDay: 15),
            sleepMinutes: points(sleepBaseline) + points([540], startingDay: 15),
            now: date(day: 15, hour: 12), calendar: calendar)
        XCTAssertEqual(result.factors[2].push, .neutral)
        XCTAssertTrue(result.factors[2].detail.contains("睡眠偏长只记中性"))
        XCTAssertEqual(result.verdict, .consistentStrain)
        XCTAssertEqual(result.directionalCount, 1)
    }

    // MARK: - 活动与当晚睡眠

    func testActivitySleepAssociation() {
        // 活动日 1–5 步数 4000、6–10 步数 10000；
        // 睡眠按醒来日 2–11 归组：安静日后 420 分钟，活动日后 480 分钟。
        let steps = points(Array(repeating: 4000.0, count: 5)
                           + Array(repeating: 10000.0, count: 5))
        let sleep = points(Array(repeating: 420.0, count: 5)
                           + Array(repeating: 480.0, count: 5), startingDay: 2)
        let result = ActivitySleepAssociation.evaluate(steps: steps, sleepMinutes: sleep,
                                                       now: date(day: 11, hour: 12),
                                                       calendar: calendar)
        XCTAssertEqual(result.pairCount, 10)
        XCTAssertEqual(result.stepsMedian!, 7000, accuracy: 0.001)
        XCTAssertEqual(result.activeDayCount, 5)
        XCTAssertEqual(result.quietDayCount, 5)
        XCTAssertTrue(result.line.contains("当晚睡眠中位数 8小时0分钟"))
        XCTAssertTrue(result.line.contains("活动多的日子当晚往往睡得久约 60 分钟"))
        XCTAssertTrue(result.line.contains("不代表因果"))
    }

    func testActivitySleepInsufficientPairs() {
        let steps = points([4000, 10000, 4000, 10000])
        let sleep = points([420, 480, 420, 480], startingDay: 2)
        let result = ActivitySleepAssociation.evaluate(steps: steps, sleepMinutes: sleep,
                                                       now: date(day: 5, hour: 12),
                                                       calendar: calendar)
        XCTAssertEqual(result.pairCount, 4)
        XCTAssertTrue(result.line.contains("关联样本不足（现有 4 对，需至少 8 对）"))
    }
}
