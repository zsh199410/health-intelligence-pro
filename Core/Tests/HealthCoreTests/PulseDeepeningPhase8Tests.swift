import XCTest
@testable import HealthCore

final class PulseDeepeningPhase8Tests: XCTestCase {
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
    /// current month is December, the six complete months are
    /// June through November 2026.
    private var now: Date { date(2026, 12, 18, 20) }

    private func session(_ year: Int, _ month: Int, _ day: Int,
                         _ tier: PulseReportQuality.Tier,
                         _ rate: Double?)
        -> PulseDeepeningPhase8.Session {
        .init(date: date(year, month, day), tier: tier, rate: rate)
    }

    private var sessions: [PulseDeepeningPhase8.Session] {
        [
            // Earlier three complete months: rates 68/70/72.
            session(2026, 6, 10, .medium, 68),
            session(2026, 7, 10, .medium, 70),
            session(2026, 8, 10, .medium, 72),
            // Recent three complete months: rates 74/76/78/74.
            session(2026, 9, 10, .medium, 74),
            session(2026, 10, 10, .medium, 76),
            session(2026, 11, 10, .medium, 78),
            session(2026, 11, 11, .low, 74),
            // Current month so far.
            session(2026, 12, 5, .medium, 80),
            session(2026, 12, 6, .unavailable, nil),
            session(2026, 12, 18, .low, 82),
            // Outside the seven-month window and in the future.
            session(2026, 5, 31, .medium, 66),
            session(2026, 12, 20, .medium, 75)
        ]
    }

    func testRateMonthlyCalendar() {
        // Rated per month [1,1,1,1,1,2,2] = 9; pooled medians
        // earlier 70, recent (74+76)/2=75 → high 5 次/分.
        let result = PulseDeepeningPhase8.rateMonthlyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 7)
        XCTAssertEqual(result.months.map(\.ratedCount),
                       [1, 1, 1, 1, 1, 2, 2])
        XCTAssertEqual(result.ratedCount, 9)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.earlierPooledMedian ?? 0, 70,
                       accuracy: 0.001)
        XCTAssertEqual(result.recentPooledMedian ?? 0, 75,
                       accuracy: 0.001)
        XCTAssertEqual(result.months[5].medianRate ?? 0, 76,
                       accuracy: 0.001)
        XCTAssertEqual(result.months[5].ratedDays, 2)
        XCTAssertTrue(result.months.last?.isCurrentMonth ?? false)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("2026年6月 1 次")
                && $0.contains("脉率中位数 68 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("本月至今（2026年12月） 2 次")
                && $0.contains("脉率中位数 81 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 3 个完整月与此前 3 个月比")
                && $0.contains("带脉率 3 → 4 次")
                && $0.contains("70 → 75 次/分")
                && $0.contains("近 3 个月高 5 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("另有 1 次记录没有有效脉率")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("单独列出不与整月比")
                && $0.contains("不等于脉率正常")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("更早的 1 次记录不在这 7 个月窗口内")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("时间在未来") && $0.contains("未计入")
        })
    }

    func testQualityMonthlyCalendar() {
        // Sessions per month [1,1,1,1,1,2,3] = 10; usable
        // earlier 3/3=100%, recent 3/4=75% → low 25 个百分点;
        // current month usable 1/3.
        let result = PulseDeepeningPhase8.qualityMonthlyCalendar(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.sessionCount),
                       [1, 1, 1, 1, 1, 2, 3])
        XCTAssertEqual(result.sessionCount, 10)
        XCTAssertEqual(result.outsideWindow, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.months[5].usableShare ?? 0, 0.5,
                       accuracy: 0.001)
        XCTAssertEqual(result.months.last?.usableShare ?? 0,
                       1.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(result.months.last?.unavailableCount, 1)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("2026年11月 2 次")
                && $0.contains("可用占 50%")
                && $0.contains("偏低 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("本月至今（2026年12月） 3 次")
                && $0.contains("可用占 33.3%")
                && $0.contains("无有效采集 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 3 个完整月与此前 3 个月比")
                && $0.contains("记录 3 → 4 次")
                && $0.contains("100% → 75%")
                && $0.contains("近 3 个月低 25 个百分点")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("只看手法稳定性")
                && $0.contains("不证明医学准确性")
                && $0.contains("不等于质量正常")
        })
    }

    func testMonthBoundaries() {
        // 5/31 is outside, 6/1 opens the first complete month,
        // 11/30 closes the last complete month, 12/1 is current.
        let boundary = [
            session(2026, 5, 31, .medium, 70),
            session(2026, 6, 1, .medium, 70),
            session(2026, 11, 30, .medium, 70),
            session(2026, 12, 1, .medium, 70)
        ]
        let rate = PulseDeepeningPhase8.rateMonthlyCalendar(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.months.map(\.ratedCount),
                       [1, 0, 0, 0, 0, 1, 1])
        XCTAssertEqual(rate.outsideWindow, 1)
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("2026年7月没有带脉率的记录")
        })
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("记录还不够") && $0.contains("先不下结论")
        })

        let quality = PulseDeepeningPhase8.qualityMonthlyCalendar(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.months.map(\.sessionCount),
                       [1, 0, 0, 0, 0, 1, 1])
        XCTAssertNil(quality.months[1].usableShare)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("2026年7月没有记录")
        })
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("记录还不够") && $0.contains("先不下结论")
        })
    }

    func testEmptyAndUnratedOnly() {
        let emptyRate = PulseDeepeningPhase8.rateMonthlyCalendar(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.months.count, 7)
        XCTAssertNil(emptyRate.earlierPooledMedian)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase8.qualityMonthlyCalendar(
            sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.months.first?.usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        let unrated = [
            session(2026, 12, 5, .low, nil),
            session(2026, 12, 6, .low, 0)
        ]
        let rate = PulseDeepeningPhase8.rateMonthlyCalendar(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(rate.ratedCount, 0)
        XCTAssertEqual(rate.unratedCount, 2)
        let quality = PulseDeepeningPhase8.qualityMonthlyCalendar(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(quality.sessionCount, 2)
        XCTAssertEqual(quality.months.last?.sessionCount, 2)
    }
}
