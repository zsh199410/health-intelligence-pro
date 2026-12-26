import XCTest
@testable import HealthCore

final class TodayDeepeningPhase2Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    // MARK: 周目标达成率（now = 2026-12-17 周四中午，今天不计）

    func testWeeklyGoalAttainmentWithPriorDelta() {
        // 近7完整日 12-10..12-16：9000/8000/7000/10000/6000/8500/5000，达成 4 天。
        let recentValues: [Double] = [9000, 8000, 7000, 10000, 6000, 8500, 5000]
        var points = zip(10...16, recentValues).map {
            TrendPoint(recordedAt: date(12, $0.0), value: $0.1)
        }
        // 前7日 12-03..12-09：3 天 9000、4 天 1000，达成 3 天。
        let priorValues: [Double] = [9000, 9000, 9000, 1000, 1000, 1000, 1000]
        points += zip(3...9, priorValues).map {
            TrendPoint(recordedAt: date(12, $0.0), value: $0.1)
        }
        // 今天与未来点不计；同日小点不覆盖最大值。
        points.append(TrendPoint(recordedAt: date(12, 17), value: 20000))
        points.append(TrendPoint(recordedAt: date(12, 20), value: 20000))
        points.append(TrendPoint(recordedAt: date(12, 16, 8), value: 100))
        let result = TodayDeepeningPhase2.weeklyGoalAttainment(
            title: "步数", points: points, goal: 8000, unit: "步",
            now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.recentRecordedDays, 7)
        XCTAssertEqual(result.recentReachedDays, 4)
        XCTAssertEqual(result.recentPercent, 57)   // 4/7
        XCTAssertEqual(result.priorRecordedDays, 7)
        XCTAssertEqual(result.priorReachedDays, 3)
        XCTAssertEqual(result.priorPercent, 43)    // 3/7
        XCTAssertEqual(result.deltaPoints, 14)
        XCTAssertTrue(result.summaryLine.contains("达成率 57%"))
        XCTAssertTrue(result.summaryLine.contains("比前一周高 14 个百分点"))
    }

    func testWeeklyGoalAttainmentMissingDaysNotInDenominator() {
        // 近窗只有 3 天有记录、2 天达成：分母是 3 不是 7。
        var points = [TrendPoint(recordedAt: date(12, 14), value: 9000),
                      TrendPoint(recordedAt: date(12, 15), value: 8000),
                      TrendPoint(recordedAt: date(12, 16), value: 1000)]
        // 前窗只有 2 天记录，不足 3 天不比较。
        points += [TrendPoint(recordedAt: date(12, 8), value: 9000),
                   TrendPoint(recordedAt: date(12, 9), value: 9000)]
        let result = TodayDeepeningPhase2.weeklyGoalAttainment(
            title: "步数", points: points, goal: 8000, unit: "步",
            now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.recentRecordedDays, 3)
        XCTAssertEqual(result.recentPercent, 67)   // 2/3
        XCTAssertNil(result.deltaPoints)
        XCTAssertTrue(result.summaryLine.contains("无记录日不算没达成"))
        XCTAssertTrue(result.summaryLine.contains("先不比较"))
    }

    func testWeeklyGoalAttainmentEmptyAndWeeklyGoals() {
        let empty = TodayDeepeningPhase2.weeklyGoalAttainment(
            title: "睡眠", points: [TrendPoint(recordedAt: date(12, 17), value: 500)],
            goal: 480, unit: "分钟", now: date(12, 17), calendar: calendar)
        XCTAssertEqual(empty.recentRecordedDays, 0)
        XCTAssertNil(empty.recentPercent)
        XCTAssertTrue(empty.summaryLine.contains("算不出达成率"))

        let goals = TodayDeepeningPhase2.weeklyGoals(
            sleepPoints: [], stepPoints: [], energyPoints: [],
            now: date(12, 17), calendar: calendar)
        XCTAssertEqual(goals.map(\.title), ["睡眠", "步数", "活动能量"])
        XCTAssertEqual(goals.map(\.goal), [480, 8000, 400])
    }

    // MARK: 连续记录天数（now = 2026-12-17 中午）

    func testRecordingStreakIncludingToday() {
        // 12-17/16/15 连续，12-14 缺，12-13 有。
        let points = [17, 16, 15, 13].map { TrendPoint(recordedAt: date(12, $0), value: 1) }
        let result = TodayDeepeningPhase2.recordingStreak(
            title: "步数", points: points, now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.currentStreak, 3)
        XCTAssertTrue(result.recordedToday)
        XCTAssertEqual(result.longestStreak, 3)
        XCTAssertEqual(result.recordedLast7Days, 4)
        XCTAssertEqual(result.recordedLast30Days, 4)
        XCTAssertEqual(result.daysSinceLastRecord, 0)
        XCTAssertTrue(result.summaryLine.contains("已连续记录 3 天"))
    }

    func testRecordingStreakTodayMissingNotBroken() {
        // 今天还没记录，昨天起连续 3 天，不判中断。
        let points = [16, 15, 14].map { TrendPoint(recordedAt: date(12, $0), value: 1) }
        let result = TodayDeepeningPhase2.recordingStreak(
            title: "睡眠", points: points, now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.currentStreak, 3)
        XCTAssertFalse(result.recordedToday)
        XCTAssertEqual(result.daysSinceLastRecord, 1)
        XCTAssertTrue(result.summaryLine.contains("今天还没记录，不算中断"))
    }

    func testRecordingStreakBrokenAndLongest() {
        // 最近一次 12-10（7 天前），12-06..12-10 连记 5 天。
        let points = [10, 9, 8, 7, 6].map { TrendPoint(recordedAt: date(12, $0), value: 1) }
        let result = TodayDeepeningPhase2.recordingStreak(
            title: "活动能量", points: points, now: date(12, 17), calendar: calendar)
        XCTAssertEqual(result.currentStreak, 0)
        XCTAssertEqual(result.longestStreak, 5)
        XCTAssertEqual(result.daysSinceLastRecord, 7)
        XCTAssertEqual(result.recordedLast7Days, 0)
        XCTAssertTrue(result.summaryLine.contains("连续记录已中断"))
    }

    func testRecordingStreakEmptyFutureAndWindowCap() {
        let empty = TodayDeepeningPhase2.recordingStreak(
            title: "步数",
            points: [TrendPoint(recordedAt: date(12, 20), value: 1)],
            now: date(12, 17), calendar: calendar)
        XCTAssertEqual(empty.currentStreak, 0)
        XCTAssertNil(empty.daysSinceLastRecord)
        XCTAssertTrue(empty.summaryLine.contains("近30天暂无记录"))

        // 40 天前的记录不进 30 天窗口；只有昨天一条时连续 1 天。
        let capped = TodayDeepeningPhase2.recordingStreak(
            title: "步数",
            points: [TrendPoint(recordedAt: date(11, 7), value: 1),
                     TrendPoint(recordedAt: date(12, 16), value: 1)],
            now: date(12, 17), calendar: calendar)
        XCTAssertEqual(capped.currentStreak, 1)
        XCTAssertEqual(capped.longestStreak, 1)
        XCTAssertEqual(capped.recordedLast30Days, 1)
    }
}
