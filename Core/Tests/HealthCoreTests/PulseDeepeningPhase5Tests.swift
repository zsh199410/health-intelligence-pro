import XCTest
@testable import HealthCore

final class PulseDeepeningPhase5Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      _ hour: Int = 20) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour))!
    }

    /// Friday 2026-12-18 20:00 UTC (verified with `date`).
    private var now: Date { date(2026, 12, 18) }

    private func session(_ year: Int, _ month: Int, _ day: Int,
                         _ tier: PulseReportQuality.Tier)
        -> PulseDeepeningPhase5.Session {
        .init(date: date(year, month, day), tier: tier, rate: nil)
    }

    private func roundSession(_ month: Int, _ day: Int,
                              _ rates: [Double])
        -> PulseDeepeningPhase5.RoundSession {
        .init(date: date(2026, month, day), roundRates: rates)
    }

    func testSeasonalQualityComparisons() {
        // 2025冬 usable 3/4 = 75%, 2026春 none, 2026夏 2/4 = 50%,
        // 2026秋 4/5 = 80%, 本季 2026冬 2/5 = 40% (1 unavailable).
        let sessions = [
            session(2026, 1, 10, .medium), session(2026, 1, 12, .medium),
            session(2026, 1, 14, .high), session(2026, 1, 16, .low),
            session(2026, 7, 10, .medium), session(2026, 7, 12, .medium),
            session(2026, 7, 14, .low), session(2026, 7, 16, .low),
            session(2026, 10, 10, .medium), session(2026, 10, 12, .medium),
            session(2026, 10, 14, .medium), session(2026, 10, 16, .high),
            session(2026, 10, 18, .low),
            session(2026, 12, 8, .medium), session(2026, 12, 10, .medium),
            session(2026, 12, 12, .low), session(2026, 12, 14, .low),
            session(2026, 12, 16, .unavailable)
        ]
        let trend = PulseDeepeningPhase5.seasonalQualityTrend(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(trend.seasons.count, 5)
        XCTAssertEqual(trend.seasons.map(\.sessionCount), [4, 0, 4, 5, 5])
        XCTAssertEqual(trend.seasons.first?.usableShare ?? 0, 0.75,
                       accuracy: 0.001)
        XCTAssertNil(trend.seasons[1].usableShare)
        XCTAssertEqual(trend.seasons.last?.usableShare ?? 0, 0.4,
                       accuracy: 0.001)
        XCTAssertEqual(trend.seasons.last?.unavailableCount, 1)
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("本季 2026年冬（12–2月） 5 次")
                && $0.contains("可用占 40%")
                && $0.contains("无有效采集 1 次")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("2026年春（3–5月）没有记录")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("本季与上一季比") && $0.contains("80% → 40%")
                && $0.contains("本季低 40 个百分点")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("本季与去年同季比") && $0.contains("75% → 40%")
                && $0.contains("本季低 35 个百分点")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("不代表身体好坏") && $0.contains("不证明医学准确性")
        })
    }

    func testSeasonalQualityInsufficientAndEmpty() {
        // Current season only two sessions; autumn has three.
        let sessions = [
            session(2026, 10, 10, .medium), session(2026, 10, 12, .medium),
            session(2026, 10, 14, .low),
            session(2026, 12, 10, .medium), session(2026, 12, 12, .low),
            session(2026, 12, 20, .medium)
        ]
        let trend = PulseDeepeningPhase5.seasonalQualityTrend(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(trend.futureExcluded, 1)
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("还不能比") && $0.contains("两边都要满 3 次记录")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("时间在未来") && $0.contains("未计入")
        })

        let empty = PulseDeepeningPhase5.seasonalQualityTrend(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.seasons.count, 5)
        XCTAssertTrue(empty.textLines.contains {
            $0.contains("最近五个季节还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })
    }

    func testConsistencyCalendarComparison() {
        // Complete weeks start Mondays 2026-10-19 … 2026-12-07,
        // current week from 2026-12-14 (verified with `date`).
        // Prior 4 complete weeks: spreads 2, 8, 4, 9 → consistent
        // 2/4 = 50%. Recent 4: spreads 1, 3, 5, 2 → 4/4 = 100%.
        let sessions = [
            roundSession(10, 20, [74, 76, 75]),
            roundSession(10, 27, [70, 78, 74]),
            roundSession(11, 3, [73, 77, 75]),
            roundSession(11, 10, [70, 79, 74]),
            roundSession(11, 17, [75, 76, 75]),
            roundSession(11, 24, [74, 77, 75]),
            roundSession(12, 1, [73, 78, 75]),
            roundSession(12, 8, [74, 76, 75]),
            roundSession(12, 15, [74, 76, 75]),
            roundSession(12, 16, [76]),
            roundSession(12, 20, [74, 76, 75])
        ]
        let calendarResult = PulseDeepeningPhase5.consistencyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(calendarResult.weeks.count, 9)
        XCTAssertEqual(calendarResult.futureExcluded, 1)
        XCTAssertEqual(calendarResult.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(calendarResult.weeks.last?.sessionCount, 2)
        XCTAssertEqual(calendarResult.weeks.last?.multiRoundCount, 1)
        XCTAssertEqual(calendarResult.weeks.last?.consistentCount, 1)
        XCTAssertEqual(calendarResult.weeks.last?.veryConsistentCount, 1)
        XCTAssertNil(calendarResult.weeks.last?.medianSpread)
        XCTAssertTrue(calendarResult.textLines.contains {
            $0.contains("本周至今 2 次")
                && $0.contains("多轮 1 次中基本一致 1 次")
                && $0.contains("另有单轮 1 次")
        })
        XCTAssertTrue(calendarResult.textLines.contains {
            $0.contains("最近 4 个整周基本一致占比比此前 4 周提高 50 个百分点")
                && $0.contains("50% → 100%")
        })
        XCTAssertTrue(calendarResult.textLines.contains {
            $0.contains("不证明医学准确性")
        })
    }

    func testConsistencyCalendarMedianSpreadAndSingleRound() {
        // Week of 2026-12-07: spreads 2 and 6 → median 4,
        // consistent 1 of 2. Current week: single round only.
        let sessions = [
            roundSession(12, 8, [74, 76, 75]),
            roundSession(12, 9, [72, 78, 75]),
            roundSession(12, 15, [76])
        ]
        let result = PulseDeepeningPhase5.consistencyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        let lastComplete = result.weeks.dropLast().last
        XCTAssertEqual(lastComplete?.multiRoundCount, 2)
        XCTAssertEqual(lastComplete?.consistentCount, 1)
        XCTAssertEqual(lastComplete?.medianSpread ?? 0, 4, accuracy: 0.001)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("轮间最大差中位数 4 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("本周至今 1 次") && $0.contains("都是单轮")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("一周没有记录")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("整周多轮记录还不够") && $0.contains("先不下结论")
        })
    }

    func testConsistencyCalendarEmptyAndInvalidRounds() {
        let empty = PulseDeepeningPhase5.consistencyCalendar(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.weeks.count, 9)
        XCTAssertTrue(empty.textLines.contains {
            $0.contains("近 8 个整周及本周还没有把脉记录")
                && $0.contains("不代表一致性差")
        })

        // An invalid round rate voids the spread; the session counts
        // as recorded but not multi-round.
        let invalid = PulseDeepeningPhase5.RoundSession(
            date: date(2026, 12, 15), roundRates: [74, 0, 75])
        XCTAssertNil(invalid.spread)
        let result = PulseDeepeningPhase5.consistencyCalendar(
            sessions: [invalid], now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.last?.sessionCount, 1)
        XCTAssertEqual(result.weeks.last?.multiRoundCount, 0)
    }
}
