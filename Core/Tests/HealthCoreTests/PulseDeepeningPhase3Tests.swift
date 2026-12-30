import XCTest
@testable import HealthCore

final class PulseDeepeningPhase3Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: hour))!
    }

    /// Thursday 2026-12-17 20:00 UTC.
    private var now: Date { date(12, 17, 20) }

    private func session(_ month: Int, _ day: Int, _ hour: Int,
                         _ tier: PulseReportQuality.Tier = .medium,
                         _ rate: Double? = nil)
        -> PulseDeepeningPhase3.Session {
        .init(date: date(month, day, hour), tier: tier, rate: rate)
    }

    func testTimeOfDayDominantEvening() {
        let sessions = [
            session(12, 10, 20, .medium, 72), session(12, 11, 20, .medium, 74),
            session(12, 12, 21, .medium, 76), session(12, 13, 20, .medium, 78),
            session(12, 14, 19, .medium, 80),
            session(12, 10, 8, .medium, 66), session(12, 12, 8, .medium, 68),
            session(12, 14, 8, .medium, 70)
        ]
        let result = PulseDeepeningPhase3.timeOfDay(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.totalSessions, 8)
        XCTAssertEqual(result.dominantName, "晚上（18–22 点）")
        XCTAssertEqual(result.dominantShare ?? 0, 0.625, accuracy: 0.001)
        let evening = result.buckets.first { $0.name.hasPrefix("晚上") }
        XCTAssertEqual(evening?.medianRate ?? 0, 76, accuracy: 0.001)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("时段较固定") && $0.contains("62.5%")
        })
        let line = PulseDeepeningPhase3.morningEveningLine(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertTrue(line?.contains("上午脉率中位数 68") ?? false)
        XCTAssertTrue(line?.contains("晚上高 8 次/分") ?? false)
    }

    func testTimeOfDayTooFewAndFutureExcluded() {
        let sessions = [session(12, 16, 20), session(12, 18, 20)]
        let result = PulseDeepeningPhase3.timeOfDay(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(result.totalSessions, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("不足 6 次") && $0.contains("先不判断")
        })
        XCTAssertTrue(result.textLines.contains {
            $0.contains("时间在未来") && $0.contains("未计入")
        })
        XCTAssertNil(PulseDeepeningPhase3.morningEveningLine(
            sessions: sessions, now: now, calendar: calendar))
    }

    func testTimeOfDayEmpty() {
        let result = PulseDeepeningPhase3.timeOfDay(
            sessions: [], now: now, calendar: calendar)
        XCTAssertEqual(result.totalSessions, 0)
        XCTAssertTrue(result.textLines.contains {
            $0.contains("还没有把脉记录")
                && $0.contains("不等于身体有问题")
        })
    }

    func testQualityTrendImproving() {
        // Prior 4 complete weeks (Mon 10-19 … 11-09): 2 usable of 4.
        // Recent 4 complete weeks (Mon 11-16 … 12-07): 4 usable of 4.
        let sessions = [
            session(10, 20, 20, .medium), session(10, 27, 20, .low),
            session(11, 3, 20, .medium), session(11, 10, 20, .low),
            session(11, 17, 20, .medium), session(11, 24, 20, .medium),
            session(12, 1, 20, .high), session(12, 8, 20, .medium),
            session(12, 16, 20, .low)
        ]
        let trend = PulseDeepeningPhase3.qualityTrend(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertEqual(trend.weeks.count, 8)
        XCTAssertEqual(trend.weeks.last?.isCurrentWeek, true)
        XCTAssertEqual(trend.weeks.last?.sessionCount, 1)
        XCTAssertEqual(trend.weeks.last?.usableShare ?? -1, 0,
                       accuracy: 0.001)
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("提高 50 个百分点")
                && $0.contains("50% → 100%")
        })
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("本周至今 1 次")
        })
    }

    func testQualityTrendInsufficientWeeks() {
        let sessions = [session(12, 16, 20, .medium),
                        session(12, 15, 20, .medium)]
        let trend = PulseDeepeningPhase3.qualityTrend(
            sessions: sessions, now: now, calendar: calendar)
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("整周记录还不够") && $0.contains("先不下结论")
        })
        // Weeks without sessions stay missing, not zero quality.
        XCTAssertTrue(trend.weeks.dropLast().allSatisfy {
            $0.sessionCount == 0 && $0.usableShare == nil
        })
    }

    func testQualityTrendEmpty() {
        let trend = PulseDeepeningPhase3.qualityTrend(
            sessions: [], now: now, calendar: calendar)
        XCTAssertTrue(trend.textLines.contains {
            $0.contains("近 8 周还没有把脉记录")
                && $0.contains("不代表信号质量差")
        })
    }
}
