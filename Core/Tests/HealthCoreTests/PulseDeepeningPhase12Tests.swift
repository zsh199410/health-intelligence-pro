import XCTest
@testable import HealthCore

final class PulseDeepeningPhase12Tests: XCTestCase {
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
    /// 12-12 Saturday, 12-13 Sunday, 12-14 Monday,
    /// 12-19 Saturday).
    private var now: Date { date(2026, 12, 18, 20) }

    private func session(_ day: Int, _ hour: Int,
                         _ tier: PulseReportQuality.Tier,
                         _ rate: Double?)
        -> PulseDeepeningPhase12.Session {
        .init(date: date(2026, 12, day, hour), tier: tier, rate: rate)
    }

    private var sessions: [PulseDeepeningPhase12.Session] {
        [
            // Weekday Mon 14 – Fri 18: rates 70/72/74/76/78.
            session(14, 8, .medium, 70),
            session(15, 8, .medium, 72),
            session(16, 8, .low, 74),
            session(17, 8, .medium, 76),
            session(18, 8, .medium, 78),
            // Weekend Sat 12 / Sun 13: rates 68/66 plus
            // one unrated on Sunday.
            session(12, 9, .medium, 68),
            session(13, 9, .low, 66),
            session(13, 21, .unavailable, nil),
            // Future-dated Saturday, excluded.
            session(19, 9, .medium, 75)
        ]
    }

    func testRateWeekdayWeekend() {
        // Rated weekday 5 (median 74, 5 days), weekend 2
        // (median 67, 2 days); shares 5/7 and 2/7.
        let result = PulseDeepeningPhase12.rateWeekdayWeekend(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.groups.count, 2)
        XCTAssertEqual(result.groups.map(\.ratedCount), [5, 2])
        XCTAssertEqual(result.groups.map(\.ratedDays), [5, 2])
        XCTAssertEqual(result.ratedCount, 7)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.groups[0].medianRate ?? 0, 74,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[1].medianRate ?? 0, 67,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[0].share ?? 0, 5.0 / 7.0,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[1].share ?? 0, 2.0 / 7.0,
                       accuracy: 0.001)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("工作日（周一至周五） 5 次")
                && $0.contains("占 71.4%")
                && $0.contains("脉率中位数 74 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("周末（周六、周日） 2 次")
                && $0.contains("占 28.6%")
                && $0.contains("脉率中位数 67 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("两组中位数相差 7 次/分")
                && $0.contains("不判断哪组更好")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("节假日和调休不识别")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("工作日和周末都有带脉率的记录")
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

    func testQualityWeekdayWeekend() {
        // Weekday 5 sessions, usable 4/5; weekend 3
        // sessions, usable 1/3, low 1, unavailable 1.
        let result = PulseDeepeningPhase12.qualityWeekdayWeekend(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.groups.map(\.sessionCount), [5, 3])
        XCTAssertEqual(result.sessionCount, 8)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.groups[0].usableShare ?? 0, 0.8,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[1].usableShare ?? 0,
                       1.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(result.groups[0].lowCount, 1)
        XCTAssertEqual(result.groups[1].unavailableCount, 1)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("工作日（周一至周五） 5 次")
                && $0.contains("可用占 80%")
                && $0.contains("偏低 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("周末（周六、周日） 3 次")
                && $0.contains("可用占 33.3%")
                && $0.contains("无有效采集 1 次")
        })
        // Unrounded difference 0.8 - 1/3 renders 46.7 points.
        XCTAssertTrue(result.textLines.contains {
            $0.contains("两组可用占比相差 46.7 个百分点")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("只看手法稳定性")
                && $0.contains("不证明医学准确性")
        })
    }

    func testWeekdayBoundaries() {
        // Friday and Monday are weekday; Saturday and
        // Sunday are weekend, whatever the hour. Friday
        // uses the 11th at 23:00: the 18th at 23:00 would
        // be after `now` (18th 20:00) and future-excluded.
        let boundary = [
            session(11, 23, .medium, 70),
            session(14, 0, .medium, 70),
            session(12, 0, .medium, 70),
            session(13, 23, .medium, 70)
        ]
        let rate = PulseDeepeningPhase12.rateWeekdayWeekend(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.groups.map(\.ratedCount), [2, 2])
        XCTAssertEqual(rate.groups.map(\.label),
                       ["工作日（周一至周五）", "周末（周六、周日）"])
        let quality = PulseDeepeningPhase12.qualityWeekdayWeekend(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.groups.map(\.sessionCount), [2, 2])
    }

    func testEmptyMissingAndUnratedOnly() {
        let emptyRate = PulseDeepeningPhase12.rateWeekdayWeekend(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.groups.count, 2)
        XCTAssertNil(emptyRate.groups.first?.medianRate)
        XCTAssertNil(emptyRate.groups.first?.share)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase12
            .qualityWeekdayWeekend(
                sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.groups.first?.usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        // Weekday only: weekend is named missing in both.
        let weekdayOnly = [
            session(14, 8, .medium, 70),
            session(15, 8, .low, nil)
        ]
        let rate = PulseDeepeningPhase12.rateWeekdayWeekend(
            sessions: weekdayOnly, now: now, calendar: calendar)
        XCTAssertEqual(rate.groups.map(\.ratedCount), [1, 0])
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("周末（周六、周日）没有带脉率的记录")
        })
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("还没有带脉率记录的是：周末")
                && $0.contains("不代表那几天脉率正常")
        })
        XCTAssertFalse(rate.textLines.contains {
            $0.contains("两组中位数相差")
        })
        let quality = PulseDeepeningPhase12.qualityWeekdayWeekend(
            sessions: weekdayOnly, now: now, calendar: calendar)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("还没有记录的是：周末")
                && $0.contains("不代表那几天质量正常")
        })
        XCTAssertFalse(quality.textLines.contains {
            $0.contains("两组可用占比相差")
        })
    }
}
