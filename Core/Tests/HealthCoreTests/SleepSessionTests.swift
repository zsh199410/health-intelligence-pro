import XCTest
@testable import HealthCore

final class SleepSessionTests: XCTestCase {
    private func interval(_ startOffset: TimeInterval, _ endOffset: TimeInterval, stage: SleepStage = .core) -> SleepInterval {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        return SleepInterval(start: base.addingTimeInterval(startOffset),
                             end: base.addingTimeInterval(endOffset), stage: stage)
    }

    func testEmptyIntervalsHaveNoWindow() {
        XCTAssertNil(SleepSession.window(from: []))
    }

    func testSingleIntervalIsItsOwnWindow() {
        let only = interval(0, 3_600)
        XCTAssertEqual(SleepSession.window(from: [only]), only.start...only.end)
    }

    func testContiguousNightSpansMidnight() {
        // 22:00 -> 06:00 across midnight, with a brief awakening inside.
        let intervals = [
            interval(0, 7_200, stage: .core),
            interval(7_200, 25_200, stage: .deep),
            interval(25_200, 25_800, stage: .awake),
            interval(25_800, 28_800, stage: .core)
        ]
        let window = SleepSession.window(from: intervals)
        XCTAssertEqual(window?.lowerBound, intervals.first!.start)
        XCTAssertEqual(window?.upperBound, intervals.last!.end)
    }

    func testTwoNightsSplitByLongGapKeepsOnlyLatest() {
        let previousNight = [interval(-100_000, -97_000), interval(-97_000, -75_000)]
        let latestNight = [interval(0, 7_200), interval(7_200, 28_800)]
        let window = SleepSession.window(from: previousNight + latestNight)
        XCTAssertEqual(window?.lowerBound, latestNight.first!.start)
        XCTAssertEqual(window?.upperBound, latestNight.last!.end)
    }

    func testShortGapStaysInSameSession() {
        let intervals = [interval(0, 3_600), interval(3_600 + 3_000, 7_200)]
        XCTAssertEqual(SleepSession.window(from: intervals)?.lowerBound, intervals.first!.start)
    }

    func testOverlappingIntervalsFromTwoSourcesJoin() {
        let intervals = [interval(0, 3_600, stage: .rem), interval(1_800, 3_600, stage: .rem)]
        let window = SleepSession.window(from: intervals)
        XCTAssertEqual(window?.lowerBound, intervals.first!.start)
        XCTAssertEqual(window?.upperBound, intervals[0].end)
    }

    func testSummaryExcludesEarlierSeparatedSleep() throws {
        let earlier = interval(0, 3_600)
        let latest = interval(14_400, 18_000, stage: .rem)

        let session = try XCTUnwrap(SleepSession.latest(from: [latest, earlier]))

        XCTAssertEqual(session.window, latest.start...latest.end)
        XCTAssertEqual(SleepCalculator.summarize(session.intervals).totalAsleepMinutes, 60)
    }

    func testNestedSamplesDoNotSplitOrShortenSession() throws {
        let outer = interval(0, 28_800, stage: .unspecified)
        let early = interval(900, 1_800, stage: .deep)
        let late = interval(24_000, 26_400, stage: .rem)

        let session = try XCTUnwrap(SleepSession.latest(from: [late, outer, early]))

        XCTAssertEqual(session.window, outer.start...outer.end)
        XCTAssertEqual(session.intervals.count, 3)
    }

    func testInvalidIntervalsAreIgnored() {
        let bad = SleepInterval(start: Date(timeIntervalSince1970: 1_700_003_600),
                                end: Date(timeIntervalSince1970: 1_700_000_000), stage: .core)
        XCTAssertNil(SleepSession.window(from: [bad]))
    }

    // MARK: - Main sleep vs nap (P0-3 F2)

    private var shanghai: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        shanghai.date(from: DateComponents(year: 2026, month: 12, day: day,
                                           hour: hour, minute: minute))!
    }

    func testNapDoesNotDisplaceMainNightSleep() throws {
        // Night 23:12 -> 07:00 (468 min) plus a 40 min afternoon nap.
        let night = SleepInterval(start: at(12, 23, 12), end: at(13, 7), stage: .core)
        let nap = SleepInterval(start: at(13, 14, 20), end: at(13, 15), stage: .core)
        let result = try XCTUnwrap(SleepSession.mainSleep(from: [nap, night], calendar: shanghai))
        XCTAssertEqual(result.main.asleepMinutes, 468)
        XCTAssertEqual(result.main.window.upperBound, at(13, 7))
        XCTAssertEqual(result.nap?.asleepMinutes, 40)
    }

    func testOnlyNapFallsBackToLatestSession() throws {
        let nap = SleepInterval(start: at(13, 14, 20), end: at(13, 15), stage: .core)
        let result = try XCTUnwrap(SleepSession.mainSleep(from: [nap], calendar: shanghai))
        XCTAssertEqual(result.main.asleepMinutes, 40)
        XCTAssertNil(result.nap)
    }

    func testMostRecentNightWinsOverPreviousNight() throws {
        let previous = SleepInterval(start: at(11, 23), end: at(12, 7), stage: .core)
        let recent = SleepInterval(start: at(12, 23, 30), end: at(13, 6, 30), stage: .core)
        let result = try XCTUnwrap(SleepSession.mainSleep(from: [previous, recent], calendar: shanghai))
        XCTAssertEqual(result.main.asleepMinutes, 420)
        XCTAssertNil(result.nap)
    }

    func testMorningSecondSegmentIsNotLabelledNap() throws {
        // Long night waking: 23:00-03:00 then 05:30-07:00 (gap > 2h).
        let first = SleepInterval(start: at(12, 23), end: at(13, 3), stage: .core)
        let second = SleepInterval(start: at(13, 5, 30), end: at(13, 7), stage: .core)
        let result = try XCTUnwrap(SleepSession.mainSleep(from: [first, second], calendar: shanghai))
        XCTAssertEqual(result.main.asleepMinutes, 240)
        XCTAssertNil(result.nap)
    }
}
