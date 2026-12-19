import XCTest
@testable import HealthCore

final class StressDeepeningPhase6Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 固定周五 2026-12-18（已用 date 核）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func on(_ year: Int, _ month: Int, _ day: Int,
                    _ verdict: RecoveryComposition.Verdict?) -> RecoveryHistory.Day {
        let date = calendar.date(from: DateComponents(year: year, month: month,
                                                      day: day))!
        return RecoveryHistory.Day(date: date, verdict: verdict, judgedCount: 3)
    }

    private func run(_ year: Int, _ month: Int, _ day: Int, _ count: Int,
                     _ verdict: RecoveryComposition.Verdict?) -> [RecoveryHistory.Day] {
        let start = calendar.date(from: DateComponents(year: year, month: month,
                                                       day: day))!
        return (0..<count).map { offset in
            RecoveryHistory.Day(
                date: calendar.date(byAdding: .day, value: offset, to: start)!,
                verdict: verdict, judgedCount: 3)
        }
    }

    /// 距今天数（0 = 今天，负数 = 未来）→ 逐日结论。
    private func ago(_ daysAgo: Int,
                     _ verdict: RecoveryComposition.Verdict?) -> RecoveryHistory.Day {
        let date = calendar.date(byAdding: .day, value: -daysAgo,
                                 to: calendar.startOfDay(for: now))!
        return RecoveryHistory.Day(date: date, verdict: verdict, judgedCount: 3)
    }

    // MARK: 负荷年龄分布

    func testAgeDistributionSharesAndComparison() {
        // 近 7 天（距今 0…6）：偏负荷 1 + 偏轻松 6 → 约 14%。
        // 7–29 天前（距今 7…13）：偏负荷 3 + 偏轻松 4 → 约 43%。
        // 30–89 天前（距今 30…36）：平常 7 → 0%。
        // 90 天及以上前（距今 90…99）：偏负荷 8 + 偏轻松 2 → 80%。
        var days: [RecoveryHistory.Day] = [ago(0, .consistentStrain)]
        days += (1...6).map { ago($0, .consistentEase) }
        days += (7...9).map { ago($0, .consistentStrain) }
        days += (10...13).map { ago($0, .consistentEase) }
        days += (30...36).map { ago($0, .allTypical) }
        days += (90...97).map { ago($0, .consistentStrain) }
        days += [ago(98, .consistentEase), ago(99, .consistentEase)]
        days += [ago(14, .insufficient), ago(15, nil), ago(-1, .consistentStrain)]
        let result = StrainAgeDistribution.evaluate(days: days, now: now,
                                                    calendar: calendar)
        XCTAssertEqual(result.buckets.map(\.name),
                       ["近 7 天", "7–29 天前", "30–89 天前", "90 天及以上前"])
        XCTAssertEqual(result.buckets.map(\.judgedDays), [7, 7, 7, 10])
        XCTAssertEqual(result.buckets.map(\.strainDays), [1, 3, 0, 8])
        XCTAssertEqual(result.buckets[0].strainSharePercent ?? 0, 100.0 / 7,
                       accuracy: 0.001)
        XCTAssertEqual(result.buckets[3].strainSharePercent, 80)
        XCTAssertEqual(result.judgedDays, 31)
        XCTAssertEqual(result.insufficientDays, 1)
        XCTAssertEqual(result.noRecordDays, 1)
        XCTAssertEqual(result.latestJudgedAgeDays, 0)
        XCTAssertEqual(result.futureExcluded, 1)
        // 近 7 天约 14% vs 90 天及以上前 80%：低约 66 个百分点。
        XCTAssertTrue(result.line.contains("近 7 天低约 66 个百分点"))
        XCTAssertTrue(result.line.contains("档间差不证明身体变化"))
        XCTAssertTrue(result.line.contains("1 天记录时间在未来"))
    }

    func testAgeDistributionBoundariesAndInsufficient() {
        // 年龄边界 6/7/29/30/89/90 天分档 [1,2,2,1]，每档可判断
        // 不足 7 天不给占比、不对照。
        let days = [6, 7, 29, 30, 89, 90].map { ago($0, .consistentEase) }
        let result = StrainAgeDistribution.evaluate(days: days, now: now,
                                                    calendar: calendar)
        XCTAssertEqual(result.buckets.map(\.judgedDays), [1, 2, 2, 1])
        XCTAssertNil(result.buckets[0].strainSharePercent)
        XCTAssertNil(result.buckets[3].strainSharePercent)
        XCTAssertEqual(result.latestJudgedAgeDays, 6)
        XCTAssertTrue(result.line.contains("先不对照"))
        XCTAssertTrue(result.line.contains("没有记录不等于没有负荷"))
    }

    func testAgeDistributionEmpty() {
        let result = StrainAgeDistribution.evaluate(days: [], now: now,
                                                    calendar: calendar)
        XCTAssertEqual(result.judgedDays, 0)
        XCTAssertNil(result.latestJudgedAgeDays)
        XCTAssertTrue(result.line.contains("暂无可判断"))
    }

    // MARK: 恢复季节趋势

    func testRecoverySeasonalSharesAndStreak() {
        // 2025冬：偏轻松 10/20 → 50%。2026春：无记录。
        // 2026夏：偏轻松 15/20 → 75%。2026秋：偏轻松 4/20 → 20%。
        // 本季 2026冬：偏负荷 7（12-01…07）+ 偏轻松 7（12-08…14）
        // → 50%，最长连续恢复 7 天。
        var days: [RecoveryHistory.Day] = []
        days += run(2025, 12, 1, 10, .consistentStrain)
        days += run(2025, 12, 11, 10, .consistentEase)
        days += run(2026, 6, 1, 5, .consistentStrain)
        days += run(2026, 6, 6, 15, .consistentEase)
        days += run(2026, 9, 1, 16, .consistentStrain)
        days += run(2026, 9, 17, 4, .consistentEase)
        days += run(2026, 12, 1, 7, .consistentStrain)
        days += run(2026, 12, 8, 7, .consistentEase)
        days.append(on(2026, 12, 25, .consistentEase)) // 未来不计
        let result = RecoverySeasonalTrend.evaluate(days: days, now: now,
                                                    calendar: calendar)
        XCTAssertEqual(result.seasons.map(\.label),
                       ["2025年冬（12–2月）", "2026年春（3–5月）",
                        "2026年夏（6–8月）", "2026年秋（9–11月）",
                        "2026年冬（12–2月）"])
        XCTAssertEqual(result.seasons.map(\.judgedDays), [20, 0, 20, 20, 14])
        XCTAssertEqual(result.seasons[0].easeSharePercent, 50)
        XCTAssertNil(result.seasons[1].easeSharePercent)
        XCTAssertEqual(result.seasons[2].easeSharePercent, 75)
        XCTAssertEqual(result.seasons[3].easeSharePercent, 20)
        XCTAssertEqual(result.seasons[4].easeSharePercent, 50)
        XCTAssertEqual(result.seasons[4].longestEaseStreak, 7)
        XCTAssertEqual(result.futureExcluded, 1)
        // 本季 50% vs 上一季 20%：高约 30 个百分点；vs 去年同季：基本接近。
        XCTAssertTrue(result.line.contains("本季高约 30 个百分点"))
        XCTAssertTrue(result.line.contains("基本接近"))
        XCTAssertTrue(result.line.contains("本季最长连续恢复 7 天"))
        XCTAssertTrue(result.line.contains("不证明季节是原因"))
    }

    func testRecoverySeasonalInsufficientAndStreakBroken() {
        // 本季可判断 5 天（< 14）不对照；恢复日被无记录日隔开，
        // 最长连续只有 1 天。
        var days = run(2026, 9, 1, 20, .consistentEase)
        days += [on(2026, 12, 1, .consistentEase), on(2026, 12, 3, .consistentEase),
                 on(2026, 12, 5, .consistentStrain), on(2026, 12, 6, .allTypical),
                 on(2026, 12, 7, .mixed), on(2026, 12, 8, .insufficient),
                 on(2026, 12, 9, nil)]
        let result = RecoverySeasonalTrend.evaluate(days: days, now: now,
                                                    calendar: calendar)
        let current = result.seasons[4]
        XCTAssertEqual(current.judgedDays, 5)
        XCTAssertEqual(current.easeDays, 2)
        XCTAssertEqual(current.longestEaseStreak, 1)
        XCTAssertNil(current.easeSharePercent)
        XCTAssertTrue(result.line.contains("先不对照"))
        XCTAssertTrue(result.line.contains("没有记录不等于当时没有恢复"))
    }

    func testRecoverySeasonalEmpty() {
        let result = RecoverySeasonalTrend.evaluate(days: [], now: now,
                                                    calendar: calendar)
        XCTAssertEqual(result.seasons.count, 5)
        XCTAssertEqual(result.seasons.map(\.judgedDays), [0, 0, 0, 0, 0])
        XCTAssertTrue(result.line.contains("先不对照"))
        XCTAssertTrue(result.line.contains("不是恢复分"))
    }
}
