import XCTest
@testable import HealthCore

final class PulseDeepeningPhase36Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    // No default parameters anywhere (phase 15 lesson: a
    // defaulted minute shifted positional arguments).
    private func date(_ year: Int, _ month: Int, _ day: Int,
                      _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day,
            hour: hour, minute: minute))!
    }

    /// Friday 2026-12-18 12:00 UTC (verified with Python).
    /// Recent 147 complete days: 2026-07-24 to 2026-12-17;
    /// prior 147: 2026-02-27 to 2026-07-23. Today's records
    /// use 08:00, before now, so they land in the today
    /// bucket rather than the future bucket.
    private var now: Date { date(2026, 12, 18, 12, 0) }

    private func session(_ year: Int, _ month: Int, _ day: Int,
                         _ hour: Int, _ minute: Int,
                         _ tier: PulseReportQuality.Tier,
                         _ rate: Double?)
        -> PulseDeepeningPhase36.Session {
        .init(date: date(year, month, day, hour, minute),
              tier: tier, rate: rate)
    }

    private var sessions: [PulseDeepeningPhase36.Session] {
        [
            // Prior segment, rates 68/70/72, all medium.
            session(2026, 7, 17, 8, 0, .medium, 68),
            session(2026, 7, 20, 8, 0, .medium, 70),
            session(2026, 7, 23, 23, 0, .medium, 72),
            // Recent segment, rated 72/76/78/80 (high, medium,
            // low, medium) plus one unrated unavailable.
            session(2026, 10, 30, 8, 0, .high, 72),
            session(2026, 12, 5, 8, 0, .medium, 76),
            session(2026, 12, 14, 8, 0, .low, 78),
            session(2026, 12, 15, 21, 0, .unavailable, nil),
            session(2026, 12, 17, 23, 0, .medium, 80),
            // Before the 294-day window, today, and future.
            session(2026, 2, 26, 23, 0, .medium, 66),
            session(2026, 12, 18, 8, 0, .medium, 74),
            session(2026, 12, 18, 20, 0, .medium, 74)
        ]
    }

    func testQualityRolling147() {
        // Recent 3 usable of 5 (60%), one low, one
        // unavailable; prior 3 of 3 (100%); gap 40 points
        // from unrounded shares.
        let result = PulseDeepeningPhase36.qualityRolling147(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.sessionCount),
                       [5, 3])
        XCTAssertEqual(result.segments[0].usableShare ?? -1, 0.6,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[1].usableShare ?? -1, 1,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[0].highCount, 1)
        XCTAssertEqual(result.segments[0].mediumCount, 2)
        XCTAssertEqual(result.segments[1].highCount, 0)
        XCTAssertEqual(result.segments[1].mediumCount, 3)
        XCTAssertEqual(result.segments[0].lowCount, 1)
        XCTAssertEqual(result.segments[0].unavailableCount, 1)
        XCTAssertEqual(result.outsideExcluded, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近147天 5 次")
                && $0.contains("可用占 60%")
                && $0.contains("高 1 次、中 2 次")
                && $0.contains("偏低 1 次")
                && $0.contains("无有效采集 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("此前147天 3 次")
                && $0.contains("可用占 100%")
                && $0.contains("高 0 次、中 3 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近147个完整日与紧挨着的此前147个完整日对照")
                && $0.contains("147天约二十一周")
                && $0.contains("窗口更长，比140天通常记录更多、稍稳一些，")
                && $0.contains("但更不贴近最近，占比仍可能被连续十八十九周的")
                && $0.contains("记录左右、只看个大概")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近147天可用占比比此前147天低 40 个百分点")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("只看手法稳定性")
                && $0.contains("不证明医学准确性")
        })
    }

    func testRateRolling147() {
        // Recent median (76 + 78) / 2 = 77 over 4 rated
        // sessions on 4 days; prior median 70 over 3;
        // gap 7, counts differ.
        let result = PulseDeepeningPhase36.rateRolling147(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.label),
                       ["近147天", "此前147天"])
        XCTAssertEqual(result.segments.map(\.ratedCount), [4, 3])
        XCTAssertEqual(result.segments.map(\.ratedDays), [4, 3])
        XCTAssertEqual(result.segments[0].medianRate ?? 0, 77,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[1].medianRate ?? 0, 70,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[0].minRate ?? 0, 72,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[0].maxRate ?? 0, 80,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[1].minRate ?? 0, 68,
                       accuracy: 0.001)
        XCTAssertEqual(result.segments[1].maxRate ?? 0, 72,
                       accuracy: 0.001)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.outsideExcluded, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近147天 4 次")
                && $0.contains("脉率中位数 77 次/分")
                && $0.contains("范围 72 至 80 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("此前147天 3 次")
                && $0.contains("脉率中位数 70 次/分")
                && $0.contains("范围 68 至 72 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("滚动窗口")
                && $0.contains("自然周分的周历")
                && $0.contains("十五期近30天、十六期近7天、十七期近14天、")
                && $0.contains("十八期近21天、十九期近28天、二十期近35天、"
                               + "二十一期近42天、二十二期近49天、")
                && $0.contains("二十三期近56天、二十四期近63天、"
                               + "二十五期近70天、二十六期近77天、"
                               + "二十七期近84天、二十八期近91天、二十九期近98天、三十期近105天、三十一期近112天、三十二期近119天、三十三期近126天、三十四期近133天、三十五期近140天对照口径不同")
                && $0.contains("近147个完整日与紧挨着的此前147个完整日对照")
                && $0.contains("147天约二十一周")
                && $0.contains("窗口更长，比140天通常记录更多、")
                && $0.contains("稍稳一些，但更不贴近最近，")
                && $0.contains("连续十八十九周的记录左右、只看个大概")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近147天中位数比此前147天高 7 次/分")
                && $0.contains("不判断哪段更好")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("两段记录次数不同")
                && $0.contains("容易被单次测量左右")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("另有 1 次记录没有有效脉率")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("手机光学估算")
                && $0.contains("不是中医寸、关、尺")
                && $0.contains("不证明身体变化")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("近294天窗口之前")
                && $0.contains("今天还没过完")
                && $0.contains("时间在未来")
                && $0.contains("均未计入")
        })
    }

    func testWindowBoundaries() {
        // 02-26 23:59 is before the window, 02-27 00:00
        // opens the prior segment, 07-23 23:59 closes it,
        // 07-24 00:00 opens the recent segment, 12-17
        // 23:59 closes it, 12-18 00:00 is today.
        let boundary = [
            session(2026, 2, 26, 23, 59, .medium, 70),
            session(2026, 2, 27, 0, 0, .medium, 70),
            session(2026, 7, 23, 23, 59, .medium, 70),
            session(2026, 7, 24, 0, 0, .medium, 70),
            session(2026, 12, 17, 23, 59, .medium, 70),
            session(2026, 12, 18, 0, 0, .medium, 70)
        ]
        let rate = PulseDeepeningPhase36.rateRolling147(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.segments.map(\.ratedCount), [2, 2])
        XCTAssertEqual(rate.outsideExcluded, 1)
        XCTAssertEqual(rate.todayExcluded, 1)
        XCTAssertEqual(rate.futureExcluded, 0)
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("近147天与此前147天中位数相同")
        })
        XCTAssertFalse(rate.textLines.contains {
            $0.contains("两段记录次数不同")
        })
        let quality = PulseDeepeningPhase36.qualityRolling147(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.segments.map(\.sessionCount),
                       [2, 2])
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("近147天与此前147天可用占比相同")
        })
    }

    func testEmptyAndOneSegmentOnly() {
        let emptyRate = PulseDeepeningPhase36.rateRolling147(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.segments.count, 2)
        XCTAssertNil(emptyRate.segments[0].medianRate)
        XCTAssertNil(emptyRate.segments[1].medianRate)
        XCTAssertNil(emptyRate.segments[0].minRate)
        XCTAssertNil(emptyRate.segments[0].maxRate)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("近294天还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase36.qualityRolling147(
            sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.segments[0].usableShare)
        XCTAssertNil(emptyQuality.segments[1].usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("近294天还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        // Recent only: prior segment named empty, no gap
        // line in either view, nothing filled with zero.
        let recentOnly = [
            session(2026, 12, 10, 8, 0, .medium, 72),
            session(2026, 12, 15, 8, 0, .low, nil)
        ]
        let rate = PulseDeepeningPhase36.rateRolling147(
            sessions: recentOnly, now: now, calendar: calendar)
        XCTAssertEqual(rate.segments.map(\.ratedCount), [1, 0])
        XCTAssertNil(rate.segments[1].medianRate)
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("此前147天没有带脉率的记录")
                && $0.contains("两段不能对照")
                && $0.contains("不代表那段脉率正常")
        })
        XCTAssertFalse(rate.textLines.contains {
            $0.contains("比此前147天高")
                || $0.contains("比此前147天低")
        })
        let quality = PulseDeepeningPhase36.qualityRolling147(
            sessions: recentOnly, now: now, calendar: calendar)
        XCTAssertEqual(quality.segments.map(\.sessionCount),
                       [2, 0])
        XCTAssertNil(quality.segments[1].usableShare)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("此前147天没有记录")
                && $0.contains("两段不能对照")
                && $0.contains("不代表那段质量正常")
        })
        XCTAssertFalse(quality.textLines.contains {
            $0.contains("个百分点")
        })
    }
}
