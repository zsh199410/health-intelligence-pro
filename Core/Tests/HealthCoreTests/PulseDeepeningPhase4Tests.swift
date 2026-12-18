import XCTest
@testable import HealthCore

final class PulseDeepeningPhase4Tests: XCTestCase {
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
                         _ rate: Double? = nil)
        -> PulseDeepeningPhase4.Session {
        .init(date: date(year, month, day), tier: .medium, rate: rate)
    }

    func testSeasonalTrendComparisons() {
        // 2025冬 (Jan 2026) median 72, 2026春 70, 2026夏 68,
        // 2026秋 74, 本季 2026冬 78.
        let sessions = [
            session(2026, 1, 10, 70), session(2026, 1, 12, 72),
            session(2026, 1, 14, 74),
            session(2026, 4, 10, 68), session(2026, 4, 12, 70),
            session(2026, 4, 14, 72),
            session(2026, 7, 10, 66), session(2026, 7, 12, 68),
            session(2026, 7, 14, 70),
            session(2026, 10, 10, 72), session(2026, 10, 12, 74),
            session(2026, 10, 14, 76),
            session(2026, 12, 10, 76), session(2026, 12, 12, 78),
            session(2026, 12, 14, 80)
        ]
        let trend = PulseDeepeningPhase4.seasonalTrend(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(trend.seasons.count, 5)
        XCTAssertEqual(trend.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(trend.seasons.first?.medianRate ?? 0, 72,
                       accuracy: 0.001)
        XCTAssertEqual(trend.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(trend.seasons.last?.medianRate ?? 0, 78,
                       accuracy: 0.001)
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("本季 2026年冬（12–2月） 3 次")
                && $0.contains("脉率中位数 78 次/分")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("本季与上一季比") && $0.contains("74 → 78")
                && $0.contains("本季高 4 次/分")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("本季与去年同季比") && $0.contains("72 → 78")
                && $0.contains("本季高 6 次/分")
        })
    }

    func testSeasonalTrendInsufficientAndMissing() {
        // Current season only two rated sessions; autumn has three.
        let sessions = [
            session(2026, 10, 10, 72), session(2026, 10, 12, 74),
            session(2026, 10, 14, 76),
            session(2026, 12, 10, 76), session(2026, 12, 12, 78),
            session(2026, 12, 20, 80)
        ]
        let trend = PulseDeepeningPhase4.seasonalTrend(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(trend.futureExcluded, 1)
        XCTAssertNil(trend.seasons.last?.medianRate)
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("不足 3 次") && $0.contains("先不给中位数")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("2026年夏（6–8月）没有记录")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("还不能比") && $0.contains("先不下结论")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("时间在未来") && $0.contains("未计入")
        })
    }

    func testSeasonalTrendEmpty() {
        let trend = PulseDeepeningPhase4.seasonalTrend(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(trend.seasons.count, 5)
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("最近五个季节还没有把脉记录")
                && $0.contains("不等于身体有问题")
        })
    }

    func testRetestRhythmRegularWeekly() {
        // Every 7 days: 11-06 … 12-11, five intervals of 7.
        let sessions = [
            session(2026, 11, 6), session(2026, 11, 13),
            session(2026, 11, 20), session(2026, 11, 27),
            session(2026, 12, 4), session(2026, 12, 11)
        ]
        let rhythm = PulseDeepeningPhase4.retestRhythm(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(rhythm.sessionCount, 6)
        XCTAssertEqual(rhythm.intervals, [7, 7, 7, 7, 7])
        XCTAssertEqual(rhythm.medianInterval ?? 0, 7, accuracy: 0.001)
        XCTAssertEqual(rhythm.regularity, "较规律")
        XCTAssertEqual(rhythm.daysSinceLast, 7)
        XCTAssertTrue(rhythm.textLines.contains {
            $0.contains("间隔分布：4–7 天 5 次")
        })
        XCTAssertTrue(rhythm.textLines.contains {
            $0.contains("距上次把脉 7 天")
                && $0.contains("接近你平时的复测间隔")
        })
    }

    func testRetestRhythmDispersedAndOverdue() {
        // Gaps 1, 2, 15, 3, 20 days; median 3, IQR 13 → 较分散.
        // Last session 11-11, 37 days before 12-18 → 约 12.3 倍.
        let sessions = [
            session(2026, 10, 1), session(2026, 10, 2),
            session(2026, 10, 4), session(2026, 10, 19),
            session(2026, 10, 22), session(2026, 11, 11)
        ]
        let rhythm = PulseDeepeningPhase4.retestRhythm(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(rhythm.intervals, [1, 2, 15, 3, 20])
        XCTAssertEqual(rhythm.medianInterval ?? 0, 3, accuracy: 0.001)
        XCTAssertEqual(rhythm.regularity, "较分散")
        XCTAssertEqual(rhythm.daysSinceLast, 37)
        XCTAssertTrue(rhythm.textLines.contains {
            $0.contains("已超过平时复测间隔约 12.3 倍")
        })
        XCTAssertTrue(rhythm.textLines.contains {
            $0.contains("不代表应该多久测一次")
                && $0.contains("有不适及时就医")
        })
    }

    func testRetestRhythmSameDayAndTooFew() {
        let sameDay = PulseDeepeningPhase4.retestRhythm(
            sessions: [session(2026, 12, 16), session(2026, 12, 16),
                       session(2026, 12, 17), session(2026, 12, 17),
                       session(2026, 12, 18)],
            now: now, calendar: calendar)
        XCTAssertEqual(sameDay.intervals, [0, 1, 0, 1])
        XCTAssertEqual(sameDay.medianInterval ?? -1, 0.5, accuracy: 0.001)
        XCTAssertNil(sameDay.regularity)
        XCTAssertTrue(sameDay.textLines.contains {
            $0.contains("同日连测较多")
        })

        let tooFew = PulseDeepeningPhase4.retestRhythm(
            sessions: [session(2026, 12, 17), session(2026, 12, 25)],
            now: now, calendar: calendar)
        XCTAssertEqual(tooFew.sessionCount, 1)
        XCTAssertEqual(tooFew.futureExcluded, 1)
        XCTAssertTrue(tooFew.textLines.contains {
            $0.contains("间隔还太少") && $0.contains("先不判断规律")
        })
    }

    func testRetestRhythmEmpty() {
        let rhythm = PulseDeepeningPhase4.retestRhythm(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(rhythm.sessionCount, 0)
        XCTAssertTrue(rhythm.textLines.contains {
            $0.contains("近 180 天还没有把脉记录")
                && $0.contains("不等于身体有问题")
        })
    }
}
