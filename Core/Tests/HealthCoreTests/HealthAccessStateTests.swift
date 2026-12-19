import XCTest
@testable import HealthCore

final class HealthAccessStateTests: XCTestCase {
    func testUnavailable() {
        XCTAssertEqual(HealthAccessState.classify(isAvailable: false, hasRequestedAccess: false,
                                                  hasAnyData: false, failedCount: 0, totalCount: 10,
                                                  sleepReadFailed: false), .unavailable)
    }

    func testNotDetermined() {
        XCTAssertEqual(HealthAccessState.classify(isAvailable: true, hasRequestedAccess: false,
                                                  hasAnyData: false, failedCount: 0, totalCount: 10,
                                                  sleepReadFailed: false), .notDetermined)
    }

    func testAuthorizedWithDataWinsOverPartialFailure() {
        XCTAssertEqual(HealthAccessState.classify(isAvailable: true, hasRequestedAccess: true,
                                                  hasAnyData: true, failedCount: 3, totalCount: 10,
                                                  sleepReadFailed: false), .authorizedWithData)
    }

    func testRequestedNoData() {
        XCTAssertEqual(HealthAccessState.classify(isAvailable: true, hasRequestedAccess: true,
                                                  hasAnyData: false, failedCount: 0, totalCount: 10,
                                                  sleepReadFailed: false), .requestedNoData)
    }

    func testAllQueriesFailedIsReadFailedNotNoData() {
        XCTAssertEqual(HealthAccessState.classify(isAvailable: true, hasRequestedAccess: true,
                                                  hasAnyData: false, failedCount: 10, totalCount: 10,
                                                  sleepReadFailed: true), .readFailed)
    }

    func testSleepTargetPolicySingleRange() {
        XCTAssertNil(SleepTargetPolicy.validated(239))
        XCTAssertEqual(SleepTargetPolicy.validated(240), 240)
        XCTAssertEqual(SleepTargetPolicy.validated(720), 720)
        XCTAssertNil(SleepTargetPolicy.validated(721))
        XCTAssertNil(SleepTargetPolicy.validated(1440))
        XCTAssertNil(SleepTargetPolicy.validated(.nan))
        XCTAssertEqual(SleepTargetPolicy.clamped(100), 240)
        XCTAssertEqual(SleepTargetPolicy.clamped(900), 720)
    }

    func testDayRollover() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let beforeMidnight = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 23, minute: 59))!
        let afterMidnight = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 0, minute: 1))!
        XCTAssertTrue(DayRolloverPolicy.needsRefresh(lastRefreshedAt: beforeMidnight, now: afterMidnight, calendar: calendar))
        XCTAssertFalse(DayRolloverPolicy.needsRefresh(lastRefreshedAt: afterMidnight, now: afterMidnight, calendar: calendar))
        XCTAssertTrue(DayRolloverPolicy.needsRefresh(lastRefreshedAt: nil, now: afterMidnight, calendar: calendar))
    }

    func testRefreshStampNotAdvancedOnTotalFailure() {
        XCTAssertFalse(DayRolloverPolicy.shouldAdvanceRefreshStamp(failedCount: 10, totalCount: 10,
                                                                   sleepReadFailed: true, ecgReadFailed: true))
        XCTAssertTrue(DayRolloverPolicy.shouldAdvanceRefreshStamp(failedCount: 0, totalCount: 10,
                                                                  sleepReadFailed: false, ecgReadFailed: false))
        XCTAssertTrue(DayRolloverPolicy.shouldAdvanceRefreshStamp(failedCount: 10, totalCount: 10,
                                                                  sleepReadFailed: false, ecgReadFailed: true))
    }
}
