import XCTest
@testable import HealthCore

final class TrendChartDisplayTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func point(_ day: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: date(2026, 11, day), value: value)
    }

    /// 2026-11-20 12:00 UTC, so the 7-day window is 2026-11-14 .. 2026-11-20
    /// and the 30-day window starts 2026-10-22.
    private var now: Date { date(2026, 11, 20, 12) }

    func testMissingDaysSplitIntoRuns() {
        let display = TrendChartDisplay(points: [point(14, 42), point(15, 44), point(18, 40)],
                                        selectedDays: 7, loadedWindowDays: nil,
                                        loadFailed: false, end: now, calendar: calendar)
        XCTAssertEqual(display.displayedDays, 7)
        XCTAssertFalse(display.isStale)
        XCTAssertEqual(display.runs.count, 2)
        XCTAssertEqual(display.runs[0].map(\.value), [42, 44])
        XCTAssertEqual(display.runs[1].map(\.value), [40])
        XCTAssertEqual(display.points.count, 3)
    }

    func testFuturePointsExcluded() {
        let future = TrendPoint(recordedAt: date(2026, 11, 21), value: 50)
        let display = TrendChartDisplay(points: [point(19, 42), future],
                                        selectedDays: 7, loadedWindowDays: nil,
                                        loadFailed: false, end: now, calendar: calendar)
        XCTAssertEqual(display.points.count, 1)
        XCTAssertEqual(display.points.first?.value, 42)
        XCTAssertEqual(display.lastDate, date(2026, 11, 19, 0))
    }

    func testWindowSwitchingLimitsRuns() {
        let points = [point(1, 38), point(19, 42)]
        let narrow = TrendChartDisplay(points: points, selectedDays: 7, loadedWindowDays: nil,
                                       loadFailed: false, end: now, calendar: calendar)
        XCTAssertEqual(narrow.runs.count, 1)
        XCTAssertEqual(narrow.points.count, 1)
        let wide = TrendChartDisplay(points: points, selectedDays: 30, loadedWindowDays: nil,
                                     loadFailed: false, end: now, calendar: calendar)
        XCTAssertEqual(wide.displayedDays, 30)
        XCTAssertEqual(wide.runs.count, 2)
        XCTAssertEqual(wide.points.count, 2)
    }

    func testFailedReloadKeepsOldWindow() {
        let points = [point(1, 38), point(19, 42)]
        let display = TrendChartDisplay(points: points, selectedDays: 7, loadedWindowDays: 30,
                                        loadFailed: true, end: now, calendar: calendar)
        XCTAssertTrue(display.isStale)
        XCTAssertEqual(display.displayedDays, 30)
        XCTAssertEqual(display.points.count, 2)
    }

    func testFailedReloadWithoutPointsIsNotStale() {
        let display = TrendChartDisplay(points: [], selectedDays: 7, loadedWindowDays: 30,
                                        loadFailed: true, end: now, calendar: calendar)
        XCTAssertFalse(display.isStale)
        XCTAssertEqual(display.displayedDays, 7)
        XCTAssertTrue(display.runs.isEmpty)
        XCTAssertNil(display.lastDate)
    }

    func testLoadingWithMismatchedWindowKeepsOldWindow() {
        // Switching 30 -> 7 while the 7-day load is in flight: the screen
        // still shows the 30-day points, flagged as mismatched, never as
        // the newly requested 7-day window.
        let points = [point(1, 38), point(19, 42)]
        let display = TrendChartDisplay(points: points, selectedDays: 7, loadedWindowDays: 30,
                                        loadFailed: false, isLoading: true, end: now, calendar: calendar)
        XCTAssertTrue(display.isLoading)
        XCTAssertTrue(display.isWindowMismatched)
        XCTAssertFalse(display.isStale)
        XCTAssertEqual(display.displayedDays, 30)
        XCTAssertEqual(display.points.count, 2)
    }

    func testLoadingWithNoPointsIsNotStale() {
        let display = TrendChartDisplay(points: [], selectedDays: 7, loadedWindowDays: nil,
                                        loadFailed: false, isLoading: true, end: now, calendar: calendar)
        XCTAssertTrue(display.isLoading)
        XCTAssertFalse(display.isStale)
        XCTAssertFalse(display.isWindowMismatched)
        XCTAssertEqual(display.displayedDays, 7)
        XCTAssertTrue(display.runs.isEmpty)
    }

    func testLoadedWindowMatchesSelectedWhenNotLoading() {
        let display = TrendChartDisplay(points: [point(19, 42)], selectedDays: 30, loadedWindowDays: 30,
                                        loadFailed: false, end: now, calendar: calendar)
        XCTAssertFalse(display.isLoading)
        XCTAssertFalse(display.isWindowMismatched)
        XCTAssertEqual(display.displayedDays, 30)
    }

    func testSharedRequestAcrossPagesKeepsEachWindow() {
        // Build 31: two pages share one view-model request (one `trends`
        // entry and one loaded window per metric). Page A switches 30 -> 7
        // while the 7-day load is in flight; page B keeps showing 30.
        // Each page derives its own window from the same points, so the
        // switch on A never re-labels B's window, and A keeps showing the
        // shared 30-day data, flagged as mismatched, until its own load
        // completes.
        let points = [point(1, 38), point(19, 42)]
        let switching = TrendChartDisplay(points: points, selectedDays: 7, loadedWindowDays: 30,
                                          loadFailed: false, isLoading: true, end: now, calendar: calendar)
        XCTAssertTrue(switching.isLoading)
        XCTAssertTrue(switching.isWindowMismatched)
        XCTAssertEqual(switching.displayedDays, 30)
        XCTAssertEqual(switching.points.count, 2)
        let steady = TrendChartDisplay(points: points, selectedDays: 30, loadedWindowDays: 30,
                                       loadFailed: false, end: now, calendar: calendar)
        XCTAssertFalse(steady.isLoading)
        XCTAssertFalse(steady.isWindowMismatched)
        XCTAssertEqual(steady.displayedDays, 30)
        XCTAssertEqual(steady.points.count, 2)
        let switched = TrendChartDisplay(points: points, selectedDays: 7, loadedWindowDays: 7,
                                         loadFailed: false, end: now, calendar: calendar)
        XCTAssertFalse(switched.isWindowMismatched)
        XCTAssertEqual(switched.displayedDays, 7)
        XCTAssertEqual(switched.points.count, 1)
        XCTAssertEqual(switched.runs.count, 1)
    }

    func testSinglePointRunSurvives() {
        let display = TrendChartDisplay(points: [point(19, 42)],
                                        selectedDays: 7, loadedWindowDays: nil,
                                        loadFailed: false, end: now, calendar: calendar)
        XCTAssertEqual(display.runs.count, 1)
        XCTAssertEqual(display.runs[0].count, 1)
        XCTAssertEqual(display.points.count, 1)
    }
}
