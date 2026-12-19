import XCTest
@testable import HealthCore

final class WeeklyHealthSummaryTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return calendar
    }
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!
    }
    private func day(_ offset: Int, _ value: Double) -> WeeklyHealthSummary.DayValue {
        .init(date: calendar.date(byAdding: .day, value: offset, to: now)!, value: value)
    }

    func testFullWeekSummary() {
        let result = WeeklyHealthSummary.generate(.init(
            sleepHours: [day(-6, 7), day(-5, 7.5), day(-4, 8), day(-1, 7.5)],
            steps: [day(-6, 6000), day(-3, 8000), day(-1, 7000)],
            restingHeartRate: [day(-6, 60), day(-5, 61), day(-2, 65), day(-1, 66)],
            hrvSDNN: [day(-6, 50), day(-5, 52), day(-2, 51), day(-1, 50)],
            pulseSessions: [
                .init(date: calendar.date(byAdding: .day, value: -5, to: now)!,
                      primary: "气虚质"),
                .init(date: calendar.date(byAdding: .day, value: -2, to: now)!,
                      primary: "气虚质"),
                .init(date: calendar.date(byAdding: .day, value: -1, to: now)!,
                      primary: "平和质"),
            ]), now: now, calendar: calendar)
        let joined = result.textLines.joined(separator: "\n")
        XCTAssertTrue(joined.contains("有记录 4 晚，平均 7.5 小时"))
        XCTAssertTrue(joined.contains("日均 7,000 步") || joined.contains("日均 7000 步"))
        XCTAssertTrue(joined.contains("静息心率"))
        XCTAssertTrue(joined.contains("呈上升方向"))
        XCTAssertTrue(joined.contains("基本平稳"))
        XCTAssertTrue(joined.contains("把脉 3 次"))
        XCTAssertTrue(joined.contains("常见倾向气虚质（2/3 次）"))
        XCTAssertTrue(joined.contains("由周初的气虚质变为最近的平和质"))
        XCTAssertTrue(result.missingItems.isEmpty)
    }

    func testMissingEverythingNamedNotInvented() {
        let result = WeeklyHealthSummary.generate(.init(), now: now, calendar: calendar)
        XCTAssertEqual(Set(result.missingItems),
                       ["主睡眠", "步数", "静息心率", "HRV SDNN", "把脉记录"])
        let joined = result.textLines.joined(separator: "\n")
        XCTAssertTrue(joined.contains("缺失不等于正常"))
        XCTAssertFalse(joined.contains("平均"))
    }

    func testOldDataOutsideWindowExcluded() {
        let result = WeeklyHealthSummary.generate(.init(
            sleepHours: [day(-10, 9), day(-8, 9)]), now: now, calendar: calendar)
        XCTAssertTrue(result.missingItems.contains("主睡眠"))
    }

    func testTrendNeedsFourDays() {
        let result = WeeklyHealthSummary.generate(.init(
            restingHeartRate: [day(-3, 60), day(-2, 62), day(-1, 64)]),
            now: now, calendar: calendar)
        XCTAssertTrue(result.missingItems.contains("静息心率"))
        XCTAssertTrue(result.textLines.joined().contains("需至少 4 天"))
    }

    func testInvalidValuesIgnored() {
        let result = WeeklyHealthSummary.generate(.init(
            sleepHours: [day(-2, .nan), day(-1, -1), day(-1, 0)]),
            now: now, calendar: calendar)
        XCTAssertTrue(result.missingItems.contains("主睡眠"))
    }

    func testPulseWithoutTendencyNamed() {
        let result = WeeklyHealthSummary.generate(.init(
            pulseSessions: [.init(date: now, primary: nil)]),
            now: now, calendar: calendar)
        XCTAssertTrue(result.missingItems.contains("体质倾向"))
        XCTAssertTrue(result.textLines.joined().contains("把脉 1 次"))
    }
}
