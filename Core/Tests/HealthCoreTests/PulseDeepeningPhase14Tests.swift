import XCTest
@testable import HealthCore

final class PulseDeepeningPhase14Tests: XCTestCase {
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

    /// Friday 2026-12-18 20:00 UTC (verified with `date`;
    /// 2024-02-29 is a leap day, 2025-12-31 is the previous
    /// year's December).
    private var now: Date { date(2026, 12, 18, 20) }

    private func session(_ year: Int, _ month: Int, _ day: Int,
                         _ hour: Int,
                         _ tier: PulseReportQuality.Tier,
                         _ rate: Double?)
        -> PulseDeepeningPhase14.Session {
        .init(date: date(year, month, day, hour),
              tier: tier, rate: rate)
    }

    private var sessions: [PulseDeepeningPhase14.Session] {
        [
            // One rated session per month in 2026, rates
            // 70, 72, ... 92 from January to December;
            // March is low quality, the rest medium.
            session(2026, 1, 15, 8, .medium, 70),
            session(2026, 2, 15, 8, .medium, 72),
            session(2026, 3, 15, 8, .low, 74),
            session(2026, 4, 15, 8, .medium, 76),
            session(2026, 5, 15, 8, .medium, 78),
            session(2026, 6, 15, 8, .medium, 80),
            session(2026, 7, 15, 8, .medium, 82),
            session(2026, 8, 15, 8, .medium, 84),
            session(2026, 9, 15, 8, .medium, 86),
            session(2026, 10, 15, 8, .medium, 88),
            session(2026, 11, 15, 8, .medium, 90),
            session(2026, 12, 15, 8, .medium, 92),
            // One unrated December session.
            session(2026, 12, 16, 21, .unavailable, nil),
            // Future-dated, excluded.
            session(2026, 12, 19, 9, .medium, 75)
        ]
    }

    func testRateMonth() {
        // One rated session per month, median is that
        // rate; shares 1/12 each, range 92 - 70 = 22.
        let result = PulseDeepeningPhase14.rateMonth(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.groups.count, 12)
        XCTAssertEqual(result.groups.map(\.label),
                       ["一月", "二月", "三月", "四月",
                        "五月", "六月", "七月", "八月",
                        "九月", "十月", "十一月", "十二月"])
        XCTAssertEqual(result.groups.map(\.ratedCount),
                       Array(repeating: 1, count: 12))
        XCTAssertEqual(result.groups.map(\.ratedDays),
                       Array(repeating: 1, count: 12))
        XCTAssertEqual(result.ratedCount, 12)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.groups[0].medianRate ?? 0, 70,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[11].medianRate ?? 0, 92,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[0].share ?? 0, 1.0 / 12.0,
                       accuracy: 0.001)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("一月 1 次")
                && $0.contains("占 8.3%")
                && $0.contains("脉率中位数 70 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("十二月 1 次")
                && $0.contains("脉率中位数 92 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("不同年份的同月合并")
                && $0.contains("不直接比多少")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("最高与最低相差 22 次/分")
                && $0.contains("不判断哪个月更好")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("一月到十二月都有带脉率的记录")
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

    func testQualityMonth() {
        // Usable everywhere except March (low only);
        // December has one medium plus one unavailable,
        // usable 1/2.
        let result = PulseDeepeningPhase14.qualityMonth(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.groups.map(\.sessionCount),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.sessionCount, 13)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.groups[0].usableShare ?? -1, 1,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[2].usableShare ?? -1, 0,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[11].usableShare ?? -1, 0.5,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[2].lowCount, 1)
        XCTAssertEqual(result.groups[11].unavailableCount, 1)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("一月 1 次")
                && $0.contains("可用占 100%")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("三月 1 次")
                && $0.contains("可用占 0%")
                && $0.contains("偏低 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("十二月 2 次")
                && $0.contains("可用占 50%")
                && $0.contains("无有效采集 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("最高与最低相差 100 个百分点")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("只看手法稳定性")
                && $0.contains("不证明医学准确性")
        })
    }

    func testMonthBoundaries() {
        // January 1 00:00 is January, the 2024 leap day
        // is February, March 1 00:00 is March, and
        // 2025-12-31 23:00 merges into December with
        // other years.
        let boundary = [
            session(2026, 1, 1, 0, .medium, 70),
            session(2024, 2, 29, 12, .medium, 70),
            session(2026, 3, 1, 0, .medium, 70),
            session(2025, 12, 31, 23, .medium, 70)
        ]
        let rate = PulseDeepeningPhase14.rateMonth(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.groups.map(\.ratedCount),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        let quality = PulseDeepeningPhase14.qualityMonth(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.groups.map(\.sessionCount),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("还没有带脉率记录的是："
                + "四月、五月、六月、七月、八月、九月、十月、十一月")
                && $0.contains("不代表那个月脉率正常")
        })
    }

    func testEmptyAndJanuaryOnly() {
        let emptyRate = PulseDeepeningPhase14.rateMonth(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.groups.count, 12)
        XCTAssertNil(emptyRate.groups.first?.medianRate)
        XCTAssertNil(emptyRate.groups.first?.share)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase14.qualityMonth(
            sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.groups.first?.usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        // January only: February to December named
        // missing, no range line in either view.
        let januaryOnly = [
            session(2026, 1, 15, 8, .medium, 70),
            session(2026, 1, 15, 21, .low, nil)
        ]
        let rate = PulseDeepeningPhase14.rateMonth(
            sessions: januaryOnly, now: now, calendar: calendar)
        XCTAssertEqual(rate.groups.map(\.ratedCount),
                       [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("二月没有带脉率的记录")
        })
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("还没有带脉率记录的是："
                + "二月、三月、四月、五月、六月、七月、"
                + "八月、九月、十月、十一月、十二月")
        })
        XCTAssertFalse(rate.textLines.contains {
            $0.contains("最高与最低相差")
        })
        let quality = PulseDeepeningPhase14.qualityMonth(
            sessions: januaryOnly, now: now, calendar: calendar)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("还没有记录的是："
                + "二月、三月、四月、五月、六月、七月、"
                + "八月、九月、十月、十一月、十二月")
                && $0.contains("不代表那个月质量正常")
        })
        XCTAssertFalse(quality.textLines.contains {
            $0.contains("最高与最低相差")
        })
    }
}
