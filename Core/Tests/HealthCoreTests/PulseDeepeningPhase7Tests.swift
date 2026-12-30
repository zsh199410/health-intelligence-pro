import XCTest
@testable import HealthCore

final class PulseDeepeningPhase7Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      _ hour: Int = 8) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour))!
    }

    /// Friday 2026-12-18 20:00 UTC (verified with `date`); the
    /// current week starts Monday 12/14, the eight complete weeks
    /// start 10/19, 10/26, 11/2, 11/9, 11/16, 11/23, 11/30, 12/7.
    private var now: Date { date(2026, 12, 18, 20) }

    private func session(_ year: Int, _ month: Int, _ day: Int,
                         _ tier: PulseReportQuality.Tier,
                         _ rate: Double?)
        -> PulseDeepeningPhase7.Session {
        .init(date: date(year, month, day), tier: tier, rate: rate)
    }

    private var sessions: [PulseDeepeningPhase7.Session] {
        [
            // Earlier four complete weeks: rates 68/70/72/70.
            session(2026, 10, 20, .medium, 68),
            session(2026, 10, 27, .medium, 70),
            session(2026, 11, 3, .medium, 72),
            session(2026, 11, 10, .medium, 70),
            // Recent four complete weeks: rates 74/76/78/76/74.
            session(2026, 11, 17, .medium, 74),
            session(2026, 11, 24, .medium, 76),
            session(2026, 12, 1, .low, 78),
            session(2026, 12, 8, .medium, 76),
            session(2026, 12, 9, .low, 74),
            // Current week so far.
            session(2026, 12, 15, .medium, 80),
            session(2026, 12, 16, .unavailable, nil),
            session(2026, 12, 18, .low, 82),
            // Outside the nine-week window and in the future.
            session(2026, 10, 18, .medium, 66),
            session(2026, 12, 20, .medium, 75)
        ]
    }

    func testRateWeeklyCalendar() {
        // Rated per week [1,1,1,1,1,1,1,2,2] = 11; pooled
        // medians earlier 70, recent 76 → high 6 次/分.
        let result = PulseDeepeningPhase7.rateWeeklyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.count, 9)
        XCTAssertEqual(result.weeks.map(\.ratedCount),
                       [1, 1, 1, 1, 1, 1, 1, 2, 2])
        XCTAssertEqual(result.ratedCount, 11)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.earlierPooledMedian ?? 0, 70,
                       accuracy: 0.001)
        XCTAssertEqual(result.recentPooledMedian ?? 0, 76,
                       accuracy: 0.001)
        XCTAssertEqual(result.weeks[7].medianRate ?? 0, 75,
                       accuracy: 0.001)
        XCTAssertEqual(result.weeks[7].ratedDays, 2)
        XCTAssertTrue(result.weeks.last?.isCurrentWeek ?? false)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("10月19日起一周 1 次")
                && $0.contains("脉率中位数 68 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("本周至今（12月14日起） 2 次")
                && $0.contains("脉率中位数 81 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 4 个完整周与此前 4 周比")
                && $0.contains("带脉率 4 → 5 次")
                && $0.contains("70 → 76 次/分")
                && $0.contains("近 4 周高 6 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("另有 1 次记录没有有效脉率")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("单独列出不与整周比")
                && $0.contains("不等于脉率正常")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("更早的 1 次记录不在这 9 周窗口内")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("时间在未来") && $0.contains("未计入")
        })
    }

    func testQualityWeeklyCalendar() {
        // Sessions per week [1,1,1,1,1,1,1,2,3] = 12; usable
        // earlier 4/4=100%, recent 3/5=60% → low 40 个百分点;
        // current week usable 1/3.
        let result = PulseDeepeningPhase7.qualityWeeklyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.weeks.map(\.sessionCount),
                       [1, 1, 1, 1, 1, 1, 1, 2, 3])
        XCTAssertEqual(result.sessionCount, 12)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.weeks[6].usableShare ?? -1, 0,
                       accuracy: 0.001)
        XCTAssertEqual(result.weeks[7].usableShare ?? 0, 0.5,
                       accuracy: 0.001)
        XCTAssertEqual(result.weeks.last?.usableShare ?? 0,
                       1.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(result.weeks.last?.unavailableCount, 1)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("11月30日起一周 1 次")
                && $0.contains("可用占 0%")
                && $0.contains("偏低 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("本周至今（12月14日起） 3 次")
                && $0.contains("可用占 33.3%")
                && $0.contains("无有效采集 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 4 个完整周与此前 4 周比")
                && $0.contains("记录 4 → 5 次")
                && $0.contains("100% → 60%")
                && $0.contains("近 4 周低 40 个百分点")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("只看手法稳定性")
                && $0.contains("不证明医学准确性")
                && $0.contains("不等于质量正常")
        })
    }

    func testWeekBoundaries() {
        // 10/18 is outside, 10/19 opens the first complete week,
        // 12/13 closes the last complete week, 12/14 is current.
        let boundary = [
            session(2026, 10, 18, .medium, 70),
            session(2026, 10, 19, .medium, 70),
            session(2026, 12, 13, .medium, 70),
            session(2026, 12, 14, .medium, 70)
        ]
        let rate = PulseDeepeningPhase7.rateWeeklyCalendar(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.weeks.map(\.ratedCount),
                       [1, 0, 0, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(rate.outsideWindow, 1)
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("10月26日起一周没有带脉率的记录")
        })
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("记录还不够") && $0.contains("先不下结论")
        })

        let quality = PulseDeepeningPhase7.qualityWeeklyCalendar(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.weeks.map(\.sessionCount),
                       [1, 0, 0, 0, 0, 0, 0, 1, 1])
        XCTAssertNil(quality.weeks[1].usableShare)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("10月26日起一周没有记录")
        })
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("记录还不够") && $0.contains("先不下结论")
        })
    }

    func testEmptyAndUnratedOnly() {
        let emptyRate = PulseDeepeningPhase7.rateWeeklyCalendar(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.weeks.count, 9)
        XCTAssertNil(emptyRate.earlierPooledMedian)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase7.qualityWeeklyCalendar(
            sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.weeks.first?.usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        // Unrated-only (nil and invalid 0): rate calendar stays
        // empty, quality still counts both sessions.
        let unrated = [
            session(2026, 12, 15, .low, nil),
            session(2026, 12, 16, .low, 0)
        ]
        let rate = PulseDeepeningPhase7.rateWeeklyCalendar(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(rate.ratedCount, 0)
        XCTAssertEqual(rate.unratedCount, 2)
        let quality = PulseDeepeningPhase7.qualityWeeklyCalendar(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(quality.sessionCount, 2)
        XCTAssertEqual(quality.weeks.last?.sessionCount, 2)
    }
}
