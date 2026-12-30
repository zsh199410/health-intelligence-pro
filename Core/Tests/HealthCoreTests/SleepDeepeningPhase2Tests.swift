import XCTest
@testable import HealthCore

final class SleepDeepeningPhase2Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    private func date(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 7))!
    }
    private func night(_ day: Int, deep: Int, total: Int = 480) -> SleepDeepeningPhase2.NightStages {
        SleepDeepeningPhase2.NightStages(
            date: date(12, day),
            minutesByStage: [.deep: deep, .rem: 96, .core: total - deep - 96, .awake: 20])
    }

    func testStageStabilityStable() {
        // 深睡占比 15/20/20/20/25%，中位 20%，四分位距 0
        let nights = [72, 96, 96, 96, 120].enumerated().map { night(10 + $0.offset, deep: $0.element) }
        let report = SleepDeepeningPhase2.stageStability(nights: nights, calendar: calendar)
        XCTAssertEqual(report.usableNights, 5)
        let deep = report.rows.first { $0.stage == .deep }!
        XCTAssertEqual(deep.medianShare ?? 0, 0.20, accuracy: 0.001)
        XCTAssertEqual(deep.iqrPoints ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(deep.level, .stable)
        XCTAssertTrue(deep.line.contains("占比中位 20%"))
    }

    func testStageStabilityVariableAndExclusions() {
        // 深睡占比 5/10/20/30/35%，Q1=10% Q3=30%，四分位距 20 个百分点
        var nights = [24, 48, 96, 144, 168].enumerated().map { night(10 + $0.offset, deep: $0.element) }
        nights.append(night(16, deep: 30, total: 120)) // 不完整夜排除
        nights.append(night(10, deep: 200, total: 300)) // 同日较短一条不覆盖
        let report = SleepDeepeningPhase2.stageStability(nights: nights, calendar: calendar)
        XCTAssertEqual(report.usableNights, 5)
        let deep = report.rows.first { $0.stage == .deep }!
        XCTAssertEqual(deep.iqrPoints ?? 0, 20, accuracy: 0.001)
        XCTAssertEqual(deep.level, .variable)
    }

    func testStageStabilityInsufficient() {
        let nights = [96, 96, 96, 96].enumerated().map { night(10 + $0.offset, deep: $0.element) }
        let report = SleepDeepeningPhase2.stageStability(nights: nights, calendar: calendar)
        XCTAssertEqual(report.usableNights, 4)
        XCTAssertEqual(report.rows.first?.level, .insufficient)
        XCTAssertNil(report.rows.first?.medianShare)
        XCTAssertTrue(report.summaryLine.contains("满 5 夜"))
    }

    func testWeekendCatchUp() {
        // 2026-12-05/06、12/13 为周六/周日醒来 540 分；工作日 7 天 420 分
        var days = [5, 6, 12, 13].map {
            SleepHistoryDay(date: date(12, $0), asleepMinutes: 540, isAnomalous: false)
        }
        days += [7, 8, 9, 10, 11, 14, 15].map {
            SleepHistoryDay(date: date(12, $0), asleepMinutes: 420, isAnomalous: false)
        }
        days.append(SleepHistoryDay(date: date(12, 16), asleepMinutes: 60, isAnomalous: true))
        days.append(SleepHistoryDay(date: date(12, 20), asleepMinutes: 600, isAnomalous: false)) // 未来排除
        let result = SleepDeepeningPhase2.weekendCatchUp(
            days: days, endingAt: date(12, 17), targetMinutes: 480, calendar: calendar)
        XCTAssertEqual(result.weekdayDays, 7)
        XCTAssertEqual(result.weekendDays, 4)
        XCTAssertEqual(result.weekdayAverage, 420)
        XCTAssertEqual(result.weekendAverage, 540)
        XCTAssertEqual(result.differenceMinutes, 120)
        XCTAssertEqual(result.weekdayShortfall, 60)
        XCTAssertTrue(result.summaryLine.contains("周末多睡约 120 分钟"))
    }

    func testWeekendCatchUpInsufficientAndConsistent() {
        let few = [SleepHistoryDay(date: date(12, 12), asleepMinutes: 540, isAnomalous: false),
                   SleepHistoryDay(date: date(12, 14), asleepMinutes: 420, isAnomalous: false)]
        let insufficient = SleepDeepeningPhase2.weekendCatchUp(
            days: few, endingAt: date(12, 17), targetMinutes: 480, calendar: calendar)
        XCTAssertNil(insufficient.differenceMinutes)
        XCTAssertTrue(insufficient.summaryLine.contains("各满 3 天"))

        var days = [5, 6, 12].map {
            SleepHistoryDay(date: date(12, $0), asleepMinutes: 470, isAnomalous: false)
        }
        days += [7, 8, 9].map {
            SleepHistoryDay(date: date(12, $0), asleepMinutes: 480, isAnomalous: false)
        }
        let consistent = SleepDeepeningPhase2.weekendCatchUp(
            days: days, endingAt: date(12, 17), targetMinutes: nil, calendar: calendar)
        XCTAssertEqual(consistent.differenceMinutes, -10)
        XCTAssertNil(consistent.weekdayShortfall)
        XCTAssertTrue(consistent.summaryLine.contains("作息比较一致"))
    }
}
