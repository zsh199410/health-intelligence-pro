import XCTest
@testable import HealthCore

final class MonthlyHealthSummaryTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return calendar
    }
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!
    }
    private func day(_ offset: Int, _ value: Double) -> WeeklyHealthSummary.DayValue {
        .init(date: calendar.date(byAdding: .day, value: offset, to: now)!, value: value)
    }
    private func session(_ offset: Int, _ primary: String?) -> WeeklyHealthSummary.PulseSession {
        .init(date: calendar.date(byAdding: .day, value: offset, to: now)!, primary: primary)
    }

    func testFullMonthSummary() {
        let result = WeeklyHealthSummary.generate(.init(
            sleepHours: [day(-25, 7), day(-18, 7.5), day(-10, 8), day(-2, 7.5)],
            steps: [day(-20, 6000), day(-9, 8000), day(-1, 7000)],
            restingHeartRate: (0..<8).map { day(-28 + $0 * 4, $0 < 4 ? 60 : 66) },
            hrvSDNN: (0..<8).map { day(-28 + $0 * 4, 50) },
            pulseSessions: [session(-20, "气虚质"), session(-12, "气虚质"),
                            session(-3, "平和质")]),
            now: now, calendar: calendar, periodDays: 30)
        XCTAssertEqual(result.periodDays, 30)
        let joined = result.textLines.joined(separator: "\n")
        XCTAssertTrue(joined.contains("月报小结 · 近30天"))
        XCTAssertTrue(joined.contains("有记录 4 晚，平均 7.5 小时"))
        XCTAssertTrue(joined.contains("日均 7,000 步") || joined.contains("日均 7000 步"))
        XCTAssertTrue(joined.contains("月初约 60 次/分"))
        XCTAssertTrue(joined.contains("呈上升方向"))
        XCTAssertTrue(joined.contains("基本平稳"))
        XCTAssertTrue(joined.contains("近30天把脉 3 次"))
        XCTAssertTrue(joined.contains("常见倾向气虚质（2/3 次）"))
        XCTAssertTrue(joined.contains("倾向由月初的气虚质变为最近的平和质"))
        XCTAssertTrue(joined.contains("单月变化先看连续记录"))
        XCTAssertTrue(result.missingItems.isEmpty)
    }

    func testMonthWindowIncludesBeyondWeekExcludesBeyondMonth() {
        let result = WeeklyHealthSummary.generate(.init(
            sleepHours: [day(-31, 9), day(-20, 8)]),
            now: now, calendar: calendar, periodDays: 30)
        XCTAssertFalse(result.missingItems.contains("主睡眠"))
        XCTAssertTrue(result.textLines.joined().contains("有记录 1 晚，平均 8 小时"))
        let weekly = WeeklyHealthSummary.generate(.init(
            sleepHours: [day(-20, 8)]), now: now, calendar: calendar)
        XCTAssertTrue(weekly.missingItems.contains("主睡眠"))
        XCTAssertEqual(weekly.periodDays, 7)
    }

    func testMonthTrendNeedsEightDays() {
        let result = WeeklyHealthSummary.generate(.init(
            restingHeartRate: (0..<7).map { day(-27 + $0 * 4, 60) }),
            now: now, calendar: calendar, periodDays: 30)
        XCTAssertTrue(result.missingItems.contains("静息心率"))
        XCTAssertTrue(result.textLines.joined().contains("需至少 8 天"))
    }

    func testMonthMissingNamedAndShareTextHasSourceAndMissingNote() {
        let result = WeeklyHealthSummary.generate(.init(),
            now: now, calendar: calendar, periodDays: 30)
        XCTAssertEqual(Set(result.missingItems),
                       ["主睡眠", "步数", "静息心率", "HRV SDNN", "把脉记录"])
        let share = result.shareText(sourceNote: "本机 Apple 健康与把脉档案")
        XCTAssertTrue(share.contains("数据来源：本机 Apple 健康与把脉档案"))
        XCTAssertTrue(share.contains("缺失说明："))
        XCTAssertTrue(share.contains("缺失不等于正常"))
        XCTAssertFalse(share.contains("平均"))
    }

    func testInvalidPeriodFallsBackToWeek() {
        let result = WeeklyHealthSummary.generate(.init(),
            now: now, calendar: calendar, periodDays: 14)
        XCTAssertEqual(result.periodDays, 7)
        XCTAssertTrue(result.textLines.first?.contains("本周小结 · 近7天") ?? false)
    }
}
