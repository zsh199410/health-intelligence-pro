import XCTest
@testable import HealthCore

final class PulseDeepeningPhase10Tests: XCTestCase {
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
    /// previous complete year is 2025, current year is 2026.
    private var now: Date { date(2026, 12, 18, 20) }

    private func session(_ year: Int, _ month: Int, _ day: Int,
                         _ tier: PulseReportQuality.Tier,
                         _ rate: Double?)
        -> PulseDeepeningPhase10.Session {
        .init(date: date(year, month, day), tier: tier, rate: rate)
    }

    private var sessions: [PulseDeepeningPhase10.Session] {
        [
            // Previous complete year 2025: rates 68/70/72/74.
            session(2025, 2, 10, .medium, 68),
            session(2025, 5, 10, .medium, 70),
            session(2025, 8, 10, .low, 72),
            session(2025, 11, 10, .medium, 74),
            // Current year so far.
            session(2026, 3, 10, .medium, 76),
            session(2026, 10, 5, .medium, 80),
            session(2026, 11, 6, .unavailable, nil),
            session(2026, 12, 18, .low, 82),
            // Outside the two-year window and in the future.
            session(2024, 12, 31, .medium, 66),
            session(2026, 12, 20, .medium, 75)
        ]
    }

    func testRateYearlyCalendar() {
        // Rated per year [4,3] = 7; medians 71 and 80.
        let result = PulseDeepeningPhase10.rateYearlyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.years.count, 2)
        XCTAssertEqual(result.years.map(\.ratedCount), [4, 3])
        XCTAssertEqual(result.ratedCount, 7)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.years[0].medianRate ?? 0, 71,
                       accuracy: 0.001)
        XCTAssertEqual(result.years[1].medianRate ?? 0, 80,
                       accuracy: 0.001)
        XCTAssertEqual(result.years[0].ratedDays, 4)
        XCTAssertEqual(result.years[0].quarterlyRatedCounts,
                       [1, 1, 1, 1])
        XCTAssertEqual(result.years[1].quarterlyRatedCounts,
                       [1, 0, 0, 2])
        XCTAssertTrue(result.years.last?.isCurrentYear ?? false)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("2025年 4 次")
                && $0.contains("年内四季 1/1/1/1 次")
                && $0.contains("脉率中位数 71 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("本年至今（2026年） 3 次")
                && $0.contains("年内四季 1/0/0/2 次")
                && $0.contains("脉率中位数 80 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("另有 1 次记录没有有效脉率")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("单独列出不与整年比")
                && $0.contains("不等于脉率正常")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("更早的 1 次记录不在这 2 个年度窗口内")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("时间在未来") && $0.contains("未计入")
        })
    }

    func testQualityYearlyCalendar() {
        // Sessions per year [4,4] = 8; usable 3/4 and 2/4.
        let result = PulseDeepeningPhase10.qualityYearlyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.years.map(\.sessionCount), [4, 4])
        XCTAssertEqual(result.sessionCount, 8)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.years[0].usableShare ?? 0, 0.75,
                       accuracy: 0.001)
        XCTAssertEqual(result.years[1].usableShare ?? 0, 0.5,
                       accuracy: 0.001)
        XCTAssertEqual(result.years[1].unavailableCount, 1)
        XCTAssertEqual(result.years[1].quarterlySessionCounts,
                       [1, 0, 0, 3])
        XCTAssertTrue(result.textLines.contains {
            $0.contains("2025年 4 次")
                && $0.contains("年内四季 1/1/1/1 次")
                && $0.contains("可用占 75%")
                && $0.contains("偏低 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("本年至今（2026年） 4 次")
                && $0.contains("可用占 50%")
                && $0.contains("无有效采集 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("只看手法稳定性")
                && $0.contains("不证明医学准确性")
                && $0.contains("不等于质量正常")
        })
    }

    func testYearBoundaries() {
        // 2024/12/31 is outside, 2025/1/1 opens the previous
        // complete year, 2025/12/31 closes it, 2026/1/1 current.
        let boundary = [
            session(2024, 12, 31, .medium, 70),
            session(2025, 1, 1, .medium, 70),
            session(2025, 12, 31, .medium, 70),
            session(2026, 1, 1, .medium, 70)
        ]
        let rate = PulseDeepeningPhase10.rateYearlyCalendar(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.years.map(\.ratedCount), [2, 1])
        XCTAssertEqual(rate.outsideWindow, 1)
        XCTAssertEqual(rate.years[0].quarterlyRatedCounts,
                       [1, 0, 0, 1])
        XCTAssertEqual(rate.years[1].quarterlyRatedCounts,
                       [1, 0, 0, 0])

        let quality = PulseDeepeningPhase10.qualityYearlyCalendar(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.years.map(\.sessionCount), [2, 1])
        XCTAssertEqual(quality.years[0].usableShare ?? 0, 1,
                       accuracy: 0.001)
    }

    func testEmptyAndUnratedOnly() {
        let emptyRate = PulseDeepeningPhase10.rateYearlyCalendar(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.years.count, 2)
        XCTAssertNil(emptyRate.years.first?.medianRate)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase10.qualityYearlyCalendar(
            sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.years.first?.usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        let unrated = [
            session(2026, 11, 5, .low, nil),
            session(2026, 12, 6, .low, 0)
        ]
        let rate = PulseDeepeningPhase10.rateYearlyCalendar(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(rate.ratedCount, 0)
        XCTAssertEqual(rate.unratedCount, 2)
        let quality = PulseDeepeningPhase10.qualityYearlyCalendar(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(quality.sessionCount, 2)
        XCTAssertEqual(quality.years.last?.sessionCount, 2)
    }
}
