import XCTest
@testable import HealthCore

final class SleepHistoryTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func interval(_ start: Date, _ end: Date, _ stage: SleepStage = .core) -> SleepInterval {
        SleepInterval(start: start, end: end, stage: stage)
    }

    /// 2026-11-20 12:00 UTC, so the 7-day window is 2026-11-14 .. 2026-11-20.
    private var now: Date { date(2026, 11, 20, 12) }

    func testEmptyIntervalsYieldSevenRecordlessDays() {
        let days = SleepHistory.days(from: [], days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.count, 7)
        XCTAssertTrue(days.allSatisfy { !$0.hasRecord && $0.asleepMinutes == 0 })
        XCTAssertEqual(days.first?.date, date(2026, 11, 14, 0))
        XCTAssertEqual(days.last?.date, date(2026, 11, 20, 0))
    }

    func testSingleNightAttributedToWakeDate() {
        let night = interval(date(2026, 11, 19, 23), date(2026, 11, 20, 7))
        let days = SleepHistory.days(from: [night], days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.asleepMinutes, 480)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 19, 0) })?.asleepMinutes, 0)
    }

    func testAwakeMinutesDoNotCountAsSleep() {
        let intervals = [
            interval(date(2026, 11, 19, 23), date(2026, 11, 20, 6)),
            interval(date(2026, 11, 20, 6), date(2026, 11, 20, 7), .awake)
        ]
        let days = SleepHistory.days(from: intervals, days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.asleepMinutes, 420)
    }

    func testDuplicateSourcesCountedOnce() {
        let night = interval(date(2026, 11, 19, 23), date(2026, 11, 20, 7))
        let days = SleepHistory.days(from: [night, night], days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.asleepMinutes, 480)
    }

    func testFutureSamplesExcluded() {
        let future = interval(date(2026, 11, 20, 13), date(2026, 11, 20, 21))
        let days = SleepHistory.days(from: [future], days: 7, endingAt: now, calendar: calendar)
        XCTAssertTrue(days.allSatisfy { !$0.hasRecord })
    }

    func testWindowClippingCountsOnlyInWindowMinutes() {
        // 2026-11-12 22:00 -> 2026-11-14 06:00; only 00:00-06:00 on 11-14 is in window.
        let long = interval(date(2026, 11, 12, 22), date(2026, 11, 14, 6))
        let days = SleepHistory.days(from: [long], days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.first?.date, date(2026, 11, 14, 0))
        XCTAssertEqual(days.last?.date, date(2026, 11, 20, 0))
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 14, 0) })?.asleepMinutes, 360)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 15, 0) })?.hasRecord, false)
        // 2026-11-13 is outside the 7-day window (2026-11-14 .. 2026-11-20),
        // so no day is returned for it; the implementation correctly returns nil.
        XCTAssertNil(days.first(where: { $0.date == date(2026, 11, 13, 0) }))
    }

    func testCrossMidnightMultiStageNightAttributedToWakeDate() {
        let intervals = [
            interval(date(2026, 11, 19, 22), date(2026, 11, 19, 23, 30), .core),
            interval(date(2026, 11, 19, 23, 30), date(2026, 11, 20, 2), .deep),
            interval(date(2026, 11, 20, 2), date(2026, 11, 20, 7), .rem)
        ]
        let days = SleepHistory.days(from: intervals, days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.asleepMinutes, 540)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 19, 0) })?.asleepMinutes, 0)
    }

    func testWholeNightAcrossMidnightWithShortAwakeGapAttributedToEarliestWakeDate() {
        // One night, 2026-11-19 22:00 -> 2026-11-20 07:00, interrupted by a
        // 1-hour awake gap (23:30 -> 00:30) shorter than SleepHistory's
        // 2-hour night gap, so the whole night stays one night. Its wake
        // date is 2026-11-20 -- the day of its first wake after midnight
        // (00:30) and of its final wake (07:00) -- so all 480 asleep
        // minutes belong to 2026-11-20 and none to 2026-11-19.
        let intervals = [
            interval(date(2026, 11, 19, 22), date(2026, 11, 19, 23, 30), .core),
            interval(date(2026, 11, 19, 23, 30), date(2026, 11, 20, 0, 30), .awake),
            interval(date(2026, 11, 20, 0, 30), date(2026, 11, 20, 2), .deep),
            interval(date(2026, 11, 20, 2), date(2026, 11, 20, 7), .rem)
        ]
        let days = SleepHistory.days(from: intervals, days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.asleepMinutes, 480)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.hasRecord, true)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 19, 0) })?.asleepMinutes, 0)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 19, 0) })?.hasRecord, false)
    }

    func testPerStageRoundedMinutesStayWithinTwoMinutesOfExactTotal() {
        // Each stage is 90 seconds (1.5 minutes), so SleepCalculator rounds
        // every stage up to 2 minutes: 4 stages x 2 = 8 totalAsleepMinutes,
        // while the exact total is 360 seconds = 6 minutes. Per-stage
        // rounding can move each of the 4 asleep stages by at most 0.5
        // minutes, so the deviation from the exact total is bounded by 2.
        let start = date(2026, 11, 19, 22)
        let intervals = [
            interval(start, start.addingTimeInterval(90), .core),
            interval(start.addingTimeInterval(90), start.addingTimeInterval(180), .deep),
            interval(start.addingTimeInterval(180), start.addingTimeInterval(270), .rem),
            interval(start.addingTimeInterval(270), start.addingTimeInterval(360), .unspecified)
        ]
        let summary = SleepCalculator.summarize(intervals)
        XCTAssertEqual(summary.minutesByStage[.core] ?? 0, 2)
        XCTAssertEqual(summary.minutesByStage[.deep] ?? 0, 2)
        XCTAssertEqual(summary.minutesByStage[.rem] ?? 0, 2)
        XCTAssertEqual(summary.minutesByStage[.unspecified] ?? 0, 2)
        XCTAssertEqual(summary.totalAsleepMinutes, 8)
        XCTAssertEqual(summary.minutesAwake, 0)
        let exactTotalSeconds = intervals.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
        let exactTotalMinutes = Int((exactTotalSeconds / 60.0).rounded())
        XCTAssertEqual(exactTotalMinutes, 6)
        XCTAssertLessThanOrEqual(abs(summary.totalAsleepMinutes - exactTotalMinutes), 2)
    }

    func testZeroDaysReturnsEmpty() {
        XCTAssertTrue(SleepHistory.days(from: [], days: 0, endingAt: now, calendar: calendar).isEmpty)
    }

    func testFirstDayWholeNightAttributedToWakeDate() {
        // The first window day is 2026-11-14. A whole night starting the
        // evening before, 2026-11-13 22:00 -> 2026-11-14 07:00, with a
        // 1-hour awake gap, must count in full (480 minutes) on its wake
        // date 2026-11-14, not only the post-midnight 420 minutes.
        let intervals = [
            interval(date(2026, 11, 13, 22), date(2026, 11, 13, 23, 30), .core),
            interval(date(2026, 11, 13, 23, 30), date(2026, 11, 14, 0, 30), .awake),
            interval(date(2026, 11, 14, 0, 30), date(2026, 11, 14, 2), .deep),
            interval(date(2026, 11, 14, 2), date(2026, 11, 14, 7), .rem)
        ]
        let days = SleepHistory.days(from: intervals, days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 14, 0) })?.asleepMinutes, 480)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 14, 0) })?.hasRecord, true)
        XCTAssertNil(days.first(where: { $0.date == date(2026, 11, 13, 0) }))
    }

    func testSleepHistoryRoundsTotalSecondsOncePerNight() {
        // Four 90-second stages in one night total 360 seconds = 6 minutes.
        // Unified per-night rounding must report 6, not the 2 + 2 + 2 + 2
        // = 8 that per-segment rounding gives in SleepCalculator.
        let start = date(2026, 11, 19, 22)
        let intervals = [
            interval(start, start.addingTimeInterval(90), .core),
            interval(start.addingTimeInterval(90), start.addingTimeInterval(180), .deep),
            interval(start.addingTimeInterval(180), start.addingTimeInterval(270), .rem),
            interval(start.addingTimeInterval(270), start.addingTimeInterval(360), .unspecified)
        ]
        let days = SleepHistory.days(from: intervals, days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 19, 0) })?.asleepMinutes, 6)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.asleepMinutes, 0)
    }

    func testAnomalousNightLongerThanOneDayClippedToWindow() {
        // One 26-hour record, 2026-11-13 20:00 -> 2026-11-14 22:00, spans
        // more than 24 hours, so it is anomalous: only its in-window
        // portion 2026-11-14 00:00 -> 22:00 (1320 minutes) counts on its
        // wake date 2026-11-14, not the whole 1560 minutes.
        let long = interval(date(2026, 11, 13, 20), date(2026, 11, 14, 22))
        let days = SleepHistory.days(from: [long], days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 14, 0) })?.asleepMinutes, 1320)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 14, 0) })?.hasRecord, true)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 14, 0) })?.isAnomalous, true)
    }

    func testSingleDayTotalCappedAt1440Minutes() {
        // One 34-hour record, 2026-11-14 00:00 -> 2026-11-15 10:00, spans
        // more than 24 hours, so only its in-window portion (2040 minutes)
        // counts on its wake date 2026-11-15; a day physically has 1440
        // minutes, so the total is bounded to 1440, not 2040.
        let long = interval(date(2026, 11, 14, 0), date(2026, 11, 15, 10))
        let days = SleepHistory.days(from: [long], days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 15, 0) })?.asleepMinutes, 1440)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 15, 0) })?.hasRecord, true)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 15, 0) })?.isAnomalous, true)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 15, 0) })?.rawAsleepMinutes, 2040)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 14, 0) })?.isAnomalous, false)
    }

    func testAnomalousNightKeepsRawTotalForTraceability() {
        // The same 34-hour record: the capped 1440 is displayed, but the
        // pre-cap 2040 stays on the day so the raw figure is traceable.
        let long = interval(date(2026, 11, 14, 0), date(2026, 11, 15, 10))
        let days = SleepHistory.days(from: [long], days: 7, endingAt: now, calendar: calendar)
        let day = days.first(where: { $0.date == date(2026, 11, 15, 0) })
        XCTAssertEqual(day?.asleepMinutes, 1440)
        XCTAssertEqual(day?.rawAsleepMinutes, 2040)
        XCTAssertEqual(day?.isAnomalous, true)
    }

    func testSpringForwardDayCapsAt1380Minutes() {
        // DST spring forward in America/New_York: 2026-03-08 has 23 hours
        // (1380 minutes), not 1440. A 34-hour record ending that day must
        // cap at 1380. Absolute span is 33 hours (the lost hour), so the
        // pre-cap total is 1980 minutes.
        var dstCalendar = Calendar(identifier: .gregorian)
        dstCalendar.timeZone = TimeZone(identifier: "America/New_York")!
        let dstNow = dstCalendar.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 12))!
        func dstDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
            dstCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        }
        let long = interval(dstDate(2026, 3, 7, 0), dstDate(2026, 3, 8, 10))
        let days = SleepHistory.days(from: [long], days: 7, endingAt: dstNow, calendar: dstCalendar)
        let day = days.first(where: { $0.date == dstDate(2026, 3, 8, 0) })
        XCTAssertEqual(day?.asleepMinutes, 1380)
        XCTAssertEqual(day?.rawAsleepMinutes, 1980)
        XCTAssertEqual(day?.isAnomalous, true)
    }

    func testLongButPlausibleNightIsNotAnomalous() {
        // A 13-hour night is long but plausible: no anomaly flag, and the
        // raw total equals the displayed total.
        let night = interval(date(2026, 11, 19, 21), date(2026, 11, 20, 10))
        let days = SleepHistory.days(from: [night], days: 7, endingAt: now, calendar: calendar)
        let day = days.first(where: { $0.date == date(2026, 11, 20, 0) })
        XCTAssertEqual(day?.asleepMinutes, 780)
        XCTAssertEqual(day?.rawAsleepMinutes, 780)
        XCTAssertEqual(day?.isAnomalous, false)
    }

    func testLongButPlausibleNightCountsInFull() {
        // A 13-hour night, 2026-11-19 21:00 -> 2026-11-20 10:00, is long
        // but plausible: all 780 minutes count on its wake date 2026-11-20.
        let night = interval(date(2026, 11, 19, 21), date(2026, 11, 20, 10))
        let days = SleepHistory.days(from: [night], days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.asleepMinutes, 780)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.hasRecord, true)
    }

    func testNightStraddlingNowCountsOnlyUpToNow() {
        // 2026-11-20 08:00 -> 14:00 with now at 12:00: only the 08:00 ->
        // 12:00 portion (240 minutes) counts on 2026-11-20.
        let night = interval(date(2026, 11, 20, 8), date(2026, 11, 20, 14))
        let days = SleepHistory.days(from: [night], days: 7, endingAt: now, calendar: calendar)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.asleepMinutes, 240)
        XCTAssertEqual(days.first(where: { $0.date == date(2026, 11, 20, 0) })?.hasRecord, true)
    }
}
