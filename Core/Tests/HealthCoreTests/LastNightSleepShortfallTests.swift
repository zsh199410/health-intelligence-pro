import XCTest
@testable import HealthCore

/// Build 32 task ① (GPT review of PR #36, comment 7436680670): the
/// Today sleep card's shortfall must come from the same verified
/// last-night session the card shows — never from the seven-day
/// recovery report, whose most recent day is the night before last.
final class LastNightSleepShortfallTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .gmt
        return value
    }
    // 2026-12-05 12:00 UTC as "now"; last night wakes today.
    private let now = Date(timeIntervalSince1970: 86400 * 100 + 12 * 3600)

    private func instant(_ days: Int, _ hours: Int, _ minutes: Int = 0) -> Date {
        now.addingTimeInterval(Double(days * 86400 + hours * 3600 + minutes * 60))
    }

    private func wakeDay(_ days: Int, minutes: Int, anomalous: Bool = false) -> SleepHistoryDay {
        SleepHistoryDay(date: calendar.startOfDay(for: instant(days, 0)),
                        asleepMinutes: minutes, isAnomalous: anomalous)
    }

    private func evaluate(target: Double? = 480, session: Int? = 468,
                          wakeDays: Int = 0,
                          history: [SleepHistoryDay]? = nil,
                          verified: Bool = true) -> LastNightSleepShortfall.Outcome? {
        let wake = calendar.startOfDay(for: instant(wakeDays, 0))
        let days = history ?? [wakeDay(wakeDays, minutes: session ?? 0)]
        return LastNightSleepShortfall.evaluate(
            targetMinutes: target, sessionMinutes: session,
            wakeDate: wake, history: days, verified: verified, calendar: calendar)
    }

    func testLastNightAndPriorNightShortfallsEachUseTheirOwnSession() {
        // Last night: 468 of a 480 target -> 12 short.
        XCTAssertEqual(evaluate(session: 468, wakeDays: 0),
                       .shortfall(minutes: 12, date: calendar.startOfDay(for: instant(0, 0))))
        // The night before: 420 of the same target -> 60 short. The
        // function takes the session it is given, not a fixed day.
        XCTAssertEqual(evaluate(session: 420, wakeDays: -1),
                       .shortfall(minutes: 60, date: calendar.startOfDay(for: instant(-1, 0))))
    }

    func testCrossMidnightNightBelongsToItsWakeDate() {
        // The night runs 23:12 yesterday -> 07:00 today, but the history
        // lookup is by wake date: only a wake-day record counts.
        let wakeDayOnly = [wakeDay(0, minutes: 468)]
        XCTAssertEqual(evaluate(session: 468, wakeDays: 0, history: wakeDayOnly),
                       .shortfall(minutes: 12, date: calendar.startOfDay(for: instant(0, 0))))
        // A record for the night's start date (yesterday) alone is not
        // enough: the wake date has no record.
        let startDayOnly = [wakeDay(-1, minutes: 468)]
        XCTAssertEqual(evaluate(session: 468, wakeDays: 0, history: startDayOnly),
                       .refused(.noRecord))
    }

    func testWakeDateYesterdayAndTodayAreDistinguished() {
        XCTAssertEqual(evaluate(session: 468, wakeDays: -1),
                       .shortfall(minutes: 12, date: calendar.startOfDay(for: instant(-1, 0))))
        XCTAssertEqual(evaluate(session: 468, wakeDays: 0),
                       .shortfall(minutes: 12, date: calendar.startOfDay(for: instant(0, 0))))
    }

    func testTargetChangeRecomputesShortfall() {
        // 480 target, 468 slept -> 12 short.
        XCTAssertEqual(evaluate(target: 480, session: 468),
                       .shortfall(minutes: 12, date: calendar.startOfDay(for: instant(0, 0))))
        // Same night, target lowered to 420 -> target reached.
        XCTAssertEqual(evaluate(target: 420, session: 468),
                       .reachedTarget(date: calendar.startOfDay(for: instant(0, 0))))
    }

    func testNoSessionRefuses() {
        XCTAssertEqual(evaluate(session: nil), .refused(.noSession))
        XCTAssertEqual(evaluate(session: 0), .refused(.noSession))
        XCTAssertEqual(LastNightSleepShortfall.evaluate(
            targetMinutes: 480, sessionMinutes: 468, wakeDate: nil,
            history: [wakeDay(0, minutes: 468)], verified: true, calendar: calendar),
            .refused(.noSession))
    }

    func testWakeDateWithoutRecordRefuses() {
        XCTAssertEqual(evaluate(session: 468, wakeDays: 0, history: []),
                       .refused(.noRecord))
        // A history day with zero minutes is "no record", not a night
        // of zero sleep.
        XCTAssertEqual(evaluate(session: 468, wakeDays: 0, history: [wakeDay(0, minutes: 0)]),
                       .refused(.noRecord))
    }

    func testAnomalousDayRefuses() {
        XCTAssertEqual(evaluate(session: 468, wakeDays: 0,
                                history: [wakeDay(0, minutes: 468, anomalous: true)]),
                       .refused(.anomalous))
    }

    func testUnverifiedDayRefuses() {
        XCTAssertEqual(evaluate(session: 468, wakeDays: 0, verified: false),
                       .refused(.notVerified))
    }

    func testReachedTarget() {
        XCTAssertEqual(evaluate(target: 480, session: 480),
                       .reachedTarget(date: calendar.startOfDay(for: instant(0, 0))))
        XCTAssertEqual(evaluate(target: 480, session: 500),
                       .reachedTarget(date: calendar.startOfDay(for: instant(0, 0))))
    }

    func testNoTargetShowsNoLine() {
        XCTAssertNil(evaluate(target: nil))
        XCTAssertNil(evaluate(target: 0))
        XCTAssertNil(evaluate(target: .infinity))
    }

    func testInvalidTargetsReturnNil() {
        // GPT review of PR #36, comment 7456249887 (P0-2): a stored
        // target must never reach Int() unvalidated — NaN / ±Inf /
        // negative / over-1440 targets show no line instead of trapping.
        XCTAssertNil(evaluate(target: -60))
        XCTAssertNil(evaluate(target: .nan))
        XCTAssertNil(evaluate(target: -.infinity))
        XCTAssertNil(evaluate(target: 1441))
        XCTAssertNil(evaluate(target: 100_000))
    }

    func testFractionalTargetRoundsLikeDisplay() {
        // evaluate() rounds the target (nearest-or-away), and
        // sleepTargetHoursText displays the same rounded value, so the
        // shown target and the shortfall math agree.
        XCTAssertEqual(evaluate(target: 479.5, session: 468),
                       .shortfall(minutes: 12, date: calendar.startOfDay(for: instant(0, 0))))
        XCTAssertEqual(evaluate(target: 479.4, session: 468),
                       .shortfall(minutes: 11, date: calendar.startOfDay(for: instant(0, 0))))
    }

    func testSessionOverOneDayRefuses() {
        // One night cannot hold more than 24 hours asleep.
        XCTAssertEqual(evaluate(session: 1441),
                       .refused(.anomalous))
        XCTAssertEqual(evaluate(session: 100_000),
                       .refused(.anomalous))
        // Exactly 1440 is the boundary: a full day asleep reaches a
        // 1440 target.
        XCTAssertEqual(evaluate(target: 1440, session: 1440),
                       .reachedTarget(date: calendar.startOfDay(for: instant(0, 0))))
    }

    func testNegativeSessionRefuses() {
        XCTAssertEqual(evaluate(session: -5), .refused(.noSession))
    }
}
