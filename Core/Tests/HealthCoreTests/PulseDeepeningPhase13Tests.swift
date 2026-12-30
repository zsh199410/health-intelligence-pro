import XCTest
@testable import HealthCore

final class PulseDeepeningPhase13Tests: XCTestCase {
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
        -> PulseDeepeningPhase13.Session {
        .init(date: date(2026, 12, day, hour), tier: tier, rate: rate)
    }

    private var sessions: [PulseDeepeningPhase13.Session] {
        [
            // Mon 14 to Fri 18: rates 70/72/74/76/78.
            session(14, 8, .medium, 70),
            session(15, 8, .medium, 72),
            session(16, 8, .low, 74),
            session(17, 8, .medium, 76),
            session(18, 8, .medium, 78),
            // Sat 12 / Sun 13: rates 68/66 plus one
            // unrated on Sunday.
            session(12, 9, .medium, 68),
            session(13, 9, .low, 66),
            session(13, 21, .unavailable, nil),
            // Future-dated Saturday, excluded.
            session(19, 9, .medium, 75)
        ]
    }

    func testRateWeekday() {
        // One rated session per weekday, median is that
        // rate; shares 1/7 each, range 78 - 66 = 12.
        let result = PulseDeepeningPhase13.rateWeekday(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.groups.count, 7)
        XCTAssertEqual(result.groups.map(\.label),
                       ["周一", "周二", "周三", "周四",
                        "周五", "周六", "周日"])
        XCTAssertEqual(result.groups.map(\.ratedCount),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.groups.map(\.ratedDays),
                       [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(result.ratedCount, 7)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.groups[0].medianRate ?? 0, 70,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[4].medianRate ?? 0, 78,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[6].medianRate ?? 0, 66,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[0].share ?? 0, 1.0 / 7.0,
                       accuracy: 0.001)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("周一 1 次")
                && $0.contains("占 14.3%")
                && $0.contains("脉率中位数 70 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("周日 1 次")
                && $0.contains("脉率中位数 66 次/分")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("最高与最低相差 12 次/分")
                && $0.contains("不判断哪天更好")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("节假日和调休不识别")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("周一到周日都有带脉率的记录")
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

    func testQualityWeekday() {
        // Usable Mon/Tue/Thu/Fri/Sat; Wed low only;
        // Sun low plus unavailable, usable 0/2.
        let result = PulseDeepeningPhase13.qualityWeekday(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.groups.map(\.sessionCount),
                       [1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.sessionCount, 8)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertEqual(result.groups[0].usableShare ?? -1, 1,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[2].usableShare ?? -1, 0,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[6].usableShare ?? -1, 0,
                       accuracy: 0.001)
        XCTAssertEqual(result.groups[2].lowCount, 1)
        XCTAssertEqual(result.groups[6].lowCount, 1)
        XCTAssertEqual(result.groups[6].unavailableCount, 1)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("周一 1 次")
                && $0.contains("可用占 100%")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("周三 1 次")
                && $0.contains("可用占 0%")
                && $0.contains("偏低 1 次")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("周日 2 次")
                && $0.contains("可用占 0%")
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

    func testWeekdayBoundaries() {
        // Monday 00:00 is Monday, Sunday 23:00 is Sunday,
        // Saturday 00:00 is Saturday, Friday 23:00 is
        // Friday (11th, since the 18th 23:00 is after
        // `now` on the 18th at 20:00).
        let boundary = [
            session(14, 0, .medium, 70),
            session(13, 23, .medium, 70),
            session(12, 0, .medium, 70),
            session(11, 23, .medium, 70)
        ]
        let rate = PulseDeepeningPhase13.rateWeekday(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(rate.groups.map(\.ratedCount),
                       [1, 0, 0, 0, 1, 1, 1])
        let quality = PulseDeepeningPhase13.qualityWeekday(
            sessions: boundary, now: now, calendar: calendar)
        XCTAssertEqual(quality.groups.map(\.sessionCount),
                       [1, 0, 0, 0, 1, 1, 1])
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("还没有带脉率记录的是：周二、周三、周四")
                && $0.contains("不代表那几天脉率正常")
        })
    }

    func testEmptyAndMondayOnly() {
        let emptyRate = PulseDeepeningPhase13.rateWeekday(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(emptyRate.groups.count, 7)
        XCTAssertNil(emptyRate.groups.first?.medianRate)
        XCTAssertNil(emptyRate.groups.first?.share)
        XCTAssertTrue(emptyRate.textLines.contains {
            $0.contains("还没有带脉率的把脉记录")
                && $0.contains("不代表脉率有问题")
        })

        let emptyQuality = PulseDeepeningPhase13.qualityWeekday(
            sessions: [], now: now, calendar: calendar)
        XCTAssertNil(emptyQuality.groups.first?.usableShare)
        XCTAssertTrue(emptyQuality.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })

        // Monday only: Tuesday to Sunday named missing,
        // no range line in either view.
        let mondayOnly = [
            session(14, 8, .medium, 70),
            session(14, 21, .low, nil)
        ]
        let rate = PulseDeepeningPhase13.rateWeekday(
            sessions: mondayOnly, now: now, calendar: calendar)
        XCTAssertEqual(rate.groups.map(\.ratedCount),
                       [1, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("周二没有带脉率的记录")
        })
        XCTAssertTrue(rate.textLines.contains {
            $0.contains("还没有带脉率记录的是："
                + "周二、周三、周四、周五、周六、周日")
        })
        XCTAssertFalse(rate.textLines.contains {
            $0.contains("最高与最低相差")
        })
        let quality = PulseDeepeningPhase13.qualityWeekday(
            sessions: mondayOnly, now: now, calendar: calendar)
        XCTAssertTrue(quality.textLines.contains {
            $0.contains("还没有记录的是："
                + "周二、周三、周四、周五、周六、周日")
                && $0.contains("不代表那几天质量正常")
        })
        XCTAssertFalse(quality.textLines.contains {
            $0.contains("最高与最低相差")
        })
    }
}
