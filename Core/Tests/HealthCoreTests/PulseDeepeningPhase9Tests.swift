import XCTest
@testable import HealthCore

final class PulseDeepeningPhase9Tests: XCTestCase {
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
    /// current quarter is 2026 Q4, the four complete quarters
    /// are 2025 Q4 through 2026 Q3.
    private var now: Date { date(2026, 12, 18, 20) }

    private func session(_ year: Int, _ month: Int, _ day: Int,
                         _ tier: PulseReportQuality.Tier,
                         _ rate: Double?)
        -> PulseDeepeningPhase9.Session {
        .init(date: date(year, month, day), tier: tier, rate: rate)
    }

    private var sessions: [PulseDeepeningPhase9.Session] {
        [
            // Earlier two complete quarters: rates 68/70/72.
            session(2025, 11, 10, .medium, 68),
            session(2025, 12, 10, .medium, 70),
            session(2026, 2, 10, .medium, 72),
            // Recent two complete quarters: rates 74/76/78/74.
            session(2026, 5, 10, .medium, 74),
            session(2026, 7, 10, .medium, 76),
            session(2026, 8, 10, .medium, 78),
            session(2026, 9, 10, .low, 74),
            // Current quarter so far.
            session(2026, 10, 5, .medium, 80),
            session(2026, 11, 6, .unavailable, nil),
            session(2026, 12, 18, .low, 82),
            // Outside the five-quarter window and in the future.
            session(2025, 9, 30, .medium, 66),
            session(2026, 12, 20, .medium, 75)
        ]
    }

    func testRateQuarterlyCalendar() {
        // Rated per quarter [2,1,1,3,2] = 9; pooled medians
        // earlier 70, recent (74+76)/2=75 → high 5 次/分.
        let result = PulseDeepeningPhase9.rateQuarterlyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.count, 5)
        XCTAssertEqual(result.quarters.map(\.ratedCount),
                       [2, 1, 1, 3, 2])
        XCTAssertEqual(result.ratedCount, 9)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.earlierPooledMedian ?? 0, 70,
                       accuracy: 0.001)
        XCTAssertEqual(result.recentPooledMedian ?? 0, 75,
                       accuracy: 0.001)
        XCTAssertEqual(result.quarters[3].medianRate ?? 0, 76,
                       accuracy: 0.001)
        XCTAssertEqual(result.quarters[3].ratedDays, 3)
        XCTAssertEqual(result.quarters[3].monthlyRatedCounts,
                       [1, 1, 1])
        XCTAssertEqual(result.quarters[4].monthlyRatedCounts,
                       [1, 0, 1])
        XCTAssertTrue(result.quarters.last?.isCurrentQuarter ?? false)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("2025年第4季度 2 次")
                && $0.contains("季内三月 0/1/1 次")
                && $0.contains("脉率中位数 69 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("本季度至今（2026年第4季度） 2 次")
                && $0.contains("季内三月 1/0/1 次")
                && $0.contains("脉率中位数 81 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 2 个完整季度与此前 2 个季度比")
                && $0.contains("带脉率 3 → 4 次")
                && $0.contains("70 → 75 次/分")
                && $0.contains("近 2 个季度高 5 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("另有 1 次记录没有有效脉率")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("单独列出不与整季比")
                && $0.contains("不等于脉率正常")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("更早的 1 次记录不在这 5 个季度窗口内")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("时间在未来") && $0.contains("未计入")
        })
    }

    func testQualityQuarterlyCalendar() {
        // Sessions per quarter [2,1,1,3,3] = 10; usable
        // earlier 3/3=100%, recent 3/4=75% → low 25 个百分点;
        // current quarter usable 1/3.
        let result = PulseDeepeningPhase9.qualityQuarterlyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.quarters.map(\.sessionCount),
                       [2, 1, 1, 3, 3])
        XCTAssertEqual(result.sessionCount, 10)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.quarters[3].usableShare ?? 0, 2.0 / 3.0,
                       accuracy: 0.001)
        XCTAssertEqual(result.quarters.last?.usableShare ?? 0,
                       1.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(result.quarters.last?.unavailableCount, 1)
        XCTAssertEqual(result.quarters.last?.monthlySessionCounts,
                       [1, 1, 1])
        XCTAssertTrue(result.textLines.contains {
            $0.contains("2026年第3季度 3 次")
                && $0.contains("季内三月 1/1/1 次")
                && $0.contains("可用占 66.7%")
                && $0.contains("偏低 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("本季度至今（2026年第4季度） 3 次")
                && $0.contains("可用占 33.3%")
                && $0.contains("无有效采集 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 2 个完整季度与此前 2 个季度比")
                && $0.contains("记录 3 → 4 次")
                && $0.contains("100% → 75%")
                && $0.contains("近 2 个季度低 25 个百分点")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("只看手法稳定性")
                && $0.contains("不证明医学准确性")
                && $0.contains("不等于质量正常")
        })
    }

    func testQuarterBoundaries() {
        // 2025/9/30 is outside, 10/1 opens the first complete
        // quarter, 2026/9/30 closes the last complete quarter,
        // 10/1 is current.
        let boundary = [
            session(2025, 9, 30, .medium, 70),
            session(2025, 10, 1, .medium, 70),
            session(2026, 9, 30, .medium, 70),
            session(2026, 10, 1, .medium, 70)
        ]
        let rate = PulseDeepeningPhase9.rateQuarterlyCalendar(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.quarters.map(\.ratedCount),
                       [1, 0, 0, 1, 1])
        XCTAssertEqual(rate.outsideWindow, 1)
        XCTAssertEqual(rate.quarters[0].monthlyRatedCounts, [1, 0, 0])
        XCTAssertEqual(rate.quarters[3].monthlyRatedCounts, [0, 0, 1])
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("2026年第1季度没有带脉率的记录")
        })
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("记录还不够") && $0.contains("先不下结论")
        })

        let quality = PulseDeepeningPhase9.qualityQuarterlyCalendar(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.quarters.map(\.sessionCount),
                       [1, 0, 0, 1, 1])
        XCTAssertNil(quality.quarters[1].usableShare)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("2026年第1季度没有记录")
        })
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("记录还不够") && $0.contains("先不下结论")
        })
    }

    func testEmptyAndUnratedOnly() {
        let emptyRate = PulseDeepeningPhase9.rateQuarterlyCalendar(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.quarters.count, 5)
        XCTAssertNil(emptyRate.earlierPooledMedian)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase9.qualityQuarterlyCalendar(
            sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.quarters.first?.usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        let unrated = [
            session(2026, 11, 5, .low, nil),
            session(2026, 12, 6, .low, 0)
        ]
        let rate = PulseDeepeningPhase9.rateQuarterlyCalendar(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(rate.ratedCount, 0)
        XCTAssertEqual(rate.unratedCount, 2)
        let quality = PulseDeepeningPhase9.qualityQuarterlyCalendar(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(quality.sessionCount, 2)
        XCTAssertEqual(quality.quarters.last?.sessionCount, 2)
    }
}
