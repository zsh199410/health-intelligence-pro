import XCTest
@testable import HealthCore

final class PulseDeepeningPhase6Tests: XCTestCase {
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
                         _ tier: PulseReportQuality.Tier,
                         _ rate: Double?)
        -> PulseDeepeningPhase6.Session {
        .init(date: date(year, month, day), tier: tier, rate: rate)
    }

    /// Ages vs 2026-12-18 (Python date differences): 12/18→0,
    /// 12/17→1, 12/16→2, 12/12→6, 12/11→7, 11/19→29,
    /// 11/18→30, 9/20→89, 9/19→90, 8/1→139, 6/1→200.
    private var sessions: [PulseDeepeningPhase6.Session] {
        [
            session(2026, 12, 18, .medium, 74),
            session(2026, 12, 17, .medium, nil),
            session(2026, 12, 16, .medium, 76),
            session(2026, 12, 12, .low, 78),
            session(2026, 12, 11, .medium, 72),
            session(2026, 11, 19, .low, 80),
            session(2026, 11, 18, .low, 70),
            session(2026, 9, 20, .unavailable, 82),
            session(2026, 9, 19, .medium, 68),
            session(2026, 8, 1, .medium, 70),
            session(2026, 6, 1, .medium, 72),
            session(2026, 12, 20, .medium, 75)
        ]
    }

    func testRateAgeDistribution() {
        // Rated buckets [3, 2, 2, 3] of 10 → shares 30/20/20/30%;
        // medians 76 / 76 / 76 / 70; recent vs old high 6 次/分.
        let result = PulseDeepeningPhase6.rateAgeDistribution(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.buckets.count, 4)
        XCTAssertEqual(result.buckets.map(\.ratedCount), [3, 2, 2, 3])
        XCTAssertEqual(result.ratedCount, 10)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.latestRatedAgeDays, 0)
        XCTAssertEqual(result.buckets.first?.share ?? 0, 0.3,
                       accuracy: 0.001)
        XCTAssertEqual(result.buckets.first?.medianRate ?? 0, 76,
                       accuracy: 0.001)
        XCTAssertEqual(result.buckets.last?.medianRate ?? 0, 70,
                       accuracy: 0.001)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 7 天 3 次") && $0.contains("占 30%")
                && $0.contains("脉率中位数 76 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("最近一次带脉率的记录是今天")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 7 天与 90 天及以上前比")
                && $0.contains("70 → 76 次/分")
                && $0.contains("近 7 天高 6 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("另有 1 次记录没有有效脉率")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("档间脉率差不证明身体变化")
                && $0.contains("不等于脉率正常")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("时间在未来") && $0.contains("未计入")
        })
    }

    func testQualityAgeDistribution() {
        // Buckets [4, 2, 2, 3] of 11 → shares 36.4/18.2/18.2/27.3%;
        // usable 3/4=75%, 1/2=50%, 0/2=0%, 3/3=100%;
        // recent vs old low 25 个百分点.
        let result = PulseDeepeningPhase6.qualityAgeDistribution(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.buckets.map(\.sessionCount), [4, 2, 2, 3])
        XCTAssertEqual(result.sessionCount, 11)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.latestAgeDays, 0)
        XCTAssertEqual(result.buckets.first?.usableShare ?? 0, 0.75,
                       accuracy: 0.001)
        XCTAssertEqual(result.buckets[2].usableShare ?? -1, 0,
                       accuracy: 0.001)
        XCTAssertEqual(result.buckets[2].unavailableCount, 1)
        XCTAssertEqual(result.buckets.last?.usableShare ?? 0, 1,
                       accuracy: 0.001)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 7 天 4 次") && $0.contains("占 36.4%")
                && $0.contains("可用占 75%")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("30–89 天前 2 次")
                && $0.contains("可用占 0%")
                && $0.contains("无有效采集 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近 7 天与 90 天及以上前比")
                && $0.contains("100% → 75%")
                && $0.contains("近 7 天低 25 个百分点")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("只看手法稳定性")
                && $0.contains("不证明医学准确性")
        })
    }

    func testAgeBucketBoundaries() {
        // Ages 6 / 7 / 29 / 30 / 89 / 90 → buckets [1, 2, 2, 1].
        let boundary = [
            session(2026, 12, 12, .medium, 74),
            session(2026, 12, 11, .medium, 74),
            session(2026, 11, 19, .medium, 74),
            session(2026, 11, 18, .medium, 74),
            session(2026, 9, 20, .medium, 74),
            session(2026, 9, 19, .medium, 74)
        ]
        let quality = PulseDeepeningPhase6.qualityAgeDistribution(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.buckets.map(\.sessionCount), [1, 2, 2, 1])
        XCTAssertEqual(quality.latestAgeDays, 6)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("最近一次把脉记录在 6 天前")
        })
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("记录还不够") && $0.contains("先不下结论")
        })

        let rate = PulseDeepeningPhase6.rateAgeDistribution(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.buckets.map(\.ratedCount), [1, 2, 2, 1])
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("带脉率记录还不够")
                && $0.contains("先不下结论")
        })
    }

    func testEmptyAndUnratedOnly() {
        let emptyRate = PulseDeepeningPhase6.rateAgeDistribution(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.buckets.count, 4)
        XCTAssertNil(emptyRate.latestRatedAgeDays)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase6.qualityAgeDistribution(
            sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.buckets.first?.usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        // Unrated-only: rate distribution stays empty, quality
        // still counts the session; invalid rate 0 is unrated.
        let unrated = [
            session(2026, 12, 17, .low, nil),
            session(2026, 12, 16, .low, 0)
        ]
        let rate = PulseDeepeningPhase6.rateAgeDistribution(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(rate.ratedCount, 0)
        XCTAssertEqual(rate.unratedCount, 2)
        let quality = PulseDeepeningPhase6.qualityAgeDistribution(
            sessions: unrated, now: now, calendar: calendar)
        XCTAssertEqual(quality.sessionCount, 2)
        XCTAssertEqual(quality.buckets.first?.sessionCount, 2)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("7–29 天前没有记录")
        })
    }
}
