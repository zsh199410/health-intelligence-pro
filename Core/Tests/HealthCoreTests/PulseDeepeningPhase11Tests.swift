import XCTest
@testable import HealthCore

final class PulseDeepeningPhase11Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      _ hour: Int) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour))!
    }

    /// Friday 2026-12-18 20:00 UTC (verified with `date`).
    private var now: Date { date(2026, 12, 18, 20) }

    private func session(_ day: Int, _ hour: Int,
                         _ tier: PulseReportQuality.Tier,
                         _ rate: Double?)
        -> PulseDeepeningPhase11.Session {
        .init(date: date(2026, 12, day, hour), tier: tier, rate: rate)
    }

    private var sessions: [PulseDeepeningPhase11.Session] {
        [
            // Morning 5–11: rates 70/72/74.
            session(10, 6, .medium, 70),
            session(11, 8, .medium, 72),
            session(12, 10, .low, 74),
            // Midday 11–17: rates 76/78.
            session(10, 12, .medium, 76),
            session(11, 16, .medium, 78),
            // Evening 17–23: rates 80/82/84 plus one unrated.
            session(10, 18, .medium, 80),
            session(11, 20, .low, 82),
            session(12, 22, .unavailable, nil),
            session(13, 19, .medium, 84),
            // Night 23–5: rates 66/68.
            session(10, 23, .medium, 66),
            session(11, 2, .low, 68),
            // Future-dated, excluded.
            session(20, 8, .medium, 75)
        ]
    }

    func testRateDaypart() {
        // Rated per segment [3,2,3,2] = 10, medians 72/77/82/67.
        let result = PulseDeepeningPhase11.rateDaypart(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 4)
        XCTAssertEqual(result.segments.map(\.ratedCount), [3, 2, 3, 2])
        XCTAssertEqual(result.ratedCount, 10)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.segments[0].medianRate ?? 0, 72,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[1].medianRate ?? 0, 77,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[2].medianRate ?? 0, 82,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[3].medianRate ?? 0, 67,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[0].share ?? 0, 0.3,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[2].ratedDays, 3)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("晨（5–11 点） 3 次")
                && $0.contains("占 30%")
                && $0.contains("脉率中位数 72 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("夜（23–5 点） 2 次")
                && $0.contains("脉率中位数 67 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("四段都有带脉率的记录")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("另有 1 次记录没有有效脉率")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("不证明身体变化")
                && $0.contains("尽量看相近时段")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("时间在未来") && $0.contains("未计入")
        })
    }

    func testQualityDaypart() {
        // Sessions per segment [3,2,4,2] = 11;
        // usable 2/3, 2/2, 2/4, 1/2.
        let result = PulseDeepeningPhase11.qualityDaypart(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.sessionCount),
                       [3, 2, 4, 2])
        XCTAssertEqual(result.sessionCount, 11)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.segments[0].usableShare ?? 0,
                       2.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(result.segments[1].usableShare ?? 0, 1,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[2].usableShare ?? 0, 0.5,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[2].unavailableCount, 1)
        XCTAssertEqual(result.segments[3].lowCount, 1)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("晨（5–11 点） 3 次")
                && $0.contains("可用占 66.7%")
                && $0.contains("偏低 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("晚（17–23 点） 4 次")
                && $0.contains("可用占 50%")
                && $0.contains("无有效采集 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("只看手法稳定性")
                && $0.contains("不证明医学准确性")
        })
    }

    func testSegmentBoundaries() {
        // 5 opens morning, 11 midday, 17 evening, 23 night;
        // 0 and 4 stay night, 10/16/22 close their segments.
        let boundary = [
            session(10, 5, .medium, 70),
            session(10, 10, .medium, 70),
            session(10, 11, .medium, 70),
            session(10, 16, .medium, 70),
            session(10, 17, .medium, 70),
            session(10, 22, .medium, 70),
            session(10, 23, .medium, 70),
            session(11, 0, .medium, 70),
            session(11, 4, .medium, 70)
        ]
        let rate = PulseDeepeningPhase11.rateDaypart(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.segments.map(\.ratedCount), [2, 2, 2, 3])
        let quality = PulseDeepeningPhase11.qualityDaypart(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.segments.map(\.sessionCount),
                       [2, 2, 2, 3])
    }

    func testEmptyMissingAndUnratedOnly() {
        let emptyRate = PulseDeepeningPhase11.rateDaypart(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.segments.count, 4)
        XCTAssertNil(emptyRate.segments.first?.medianRate)
        XCTAssertNil(emptyRate.segments.first?.share)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase11.qualityDaypart(
            sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.segments.first?.usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        // Only morning rated: the other three are named missing.
        let morningOnly = [
            session(10, 7, .medium, 70),
            session(11, 8, .low, nil)
        ]
        let rate = PulseDeepeningPhase11.rateDaypart(
            sessions: morningOnly, now: now, calendar: calendar)
        XCTAssertEqual(rate.segments.map(\.ratedCount), [1, 0, 0, 0])
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("午（11–17 点）没有带脉率的记录")
        })
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("还没有带脉率记录的时段：午、晚、夜")
                && $0.contains("不代表那个时段脉率正常")
        })
        let quality = PulseDeepeningPhase11.qualityDaypart(
            sessions: morningOnly, now: now, calendar: calendar)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("还没有记录的时段：午、晚、夜")
                && $0.contains("不代表那个时段质量正常")
        })
    }
}
