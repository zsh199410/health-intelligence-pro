import XCTest
@testable import HealthCore

final class ReportDeepeningPhase11Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核；近 90 个完整日
    /// 窗口为 2026-09-19 至 2026-12-17，今天不进窗口）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      hour: Int = 12, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day,
            hour: hour, minute: minute))!
    }

    private func series(from start: Date, days: Int, value: Double)
        -> [WeeklyHealthSummary.DayValue] {
        (0..<days).map {
            .init(date: calendar.date(byAdding: .day, value: $0, to: start)!,
                  value: value)
        }
    }

    /// 睡眠/步数晨间各 45 天、静息心率午间 45 天、HRV 晚间
    /// 45 天（均自 2026-09-19 起）；另加步数零点锚点 10 个、
    /// 窗口外 3 个（窗口前/今天/未来）。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2026, 9, 19, hour: 8),
                           days: 45, value: 8000)
        steps += series(from: date(2026, 9, 19, hour: 0),
                        days: 10, value: 8000) // 日汇总锚点
        steps.append(.init(date: date(2026, 9, 18, hour: 8), value: 8000))
        steps.append(.init(date: date(2026, 12, 18, hour: 8), value: 8000))
        steps.append(.init(date: date(2026, 12, 19, hour: 8), value: 8000))
        return .init(
            sleepHours: series(from: date(2026, 9, 19, hour: 8),
                               days: 45, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 9, 19, hour: 14),
                                     days: 45, value: 60),
            hrvSDNN: series(from: date(2026, 9, 19, hour: 20),
                            days: 45, value: 45))
    }

    // MARK: 完整度时段

    func testCompletenessDaypartCalendar() {
        // 类·天晨 90/午 45/晚 45/夜 0，应有 4×90=360，
        // 完整度 25%/13%（45/360=12.5 四舍五入）/13%/0%。
        let result = ReportDeepeningPhase11.completenessDaypartCalendar(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.count, 4)
        XCTAssertEqual(result.dayparts.map(\.categoryDays), [90, 45, 45, 0])
        XCTAssertEqual(result.dayparts.map(\.possibleCategoryDays),
                       [360, 360, 360, 360])
        XCTAssertEqual(result.dayparts.map(\.completenessPercent),
                       [25, 13, 13, 0])
        XCTAssertEqual(result.dayparts.map(\.recordedDays), [45, 45, 45, 0])
        XCTAssertEqual(result.timestampedPoints, 180)
        XCTAssertEqual(result.dayAnchoredPoints, 10)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.dayparts[0].line.contains(
            "晨（6–12时）：完整度 25%（记录 90/360 类·天，45 天至少一类有记录）"))
        XCTAssertTrue(result.dayparts[3].line.contains(
            "夜（0–6时）：近 90 个完整日里没有带时刻的记录，完整度 0%"))
        XCTAssertTrue(result.dayparts[3].line.contains("缺失不等于正常"))
        XCTAssertTrue(result.summaryLine.contains(
            "记录最集中在晨（6–12时）（25%）"))
        XCTAssertTrue(result.summaryLine.contains(
            "夜（0–6时）暂无带时刻的记录（缺失不等于正常）"))
        XCTAssertTrue(result.summaryLine.contains(
            "另有 10 个日汇总点时间戳锚定在当日零点"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不算夜间记录"))
        XCTAssertTrue(result.note.contains("覆盖低不等于不正常"))
    }

    // MARK: 归档时段

    func testArchiveDaypartCalendar() {
        // 同样本加把脉：晨 2 次、晚 1 次、夜 1 次（零点真实
        // 时刻按夜间计）、今天 1 次窗口外。
        var inputs = sampleInputs()
        inputs = .init(
            sleepHours: inputs.sleepHours, steps: inputs.steps,
            restingHeartRate: inputs.restingHeartRate,
            hrvSDNN: inputs.hrvSDNN,
            pulseSessions: [
                .init(date: date(2026, 10, 1, hour: 8)),
                .init(date: date(2026, 10, 2, hour: 9)),
                .init(date: date(2026, 10, 3, hour: 20)),
                .init(date: date(2026, 10, 4, hour: 0)),
                .init(date: date(2026, 12, 18, hour: 8)),
            ])
        let result = ReportDeepeningPhase11.archiveDaypartCalendar(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.count, 4)
        XCTAssertEqual(result.dayparts.map(\.sleepDays), [45, 0, 0, 0])
        XCTAssertEqual(result.dayparts.map(\.stepsDays), [45, 0, 0, 0])
        XCTAssertEqual(result.dayparts.map(\.restingDays), [0, 45, 0, 0])
        XCTAssertEqual(result.dayparts.map(\.hrvDays), [0, 0, 45, 0])
        XCTAssertEqual(result.dayparts.map(\.recordedDays), [45, 45, 45, 0])
        XCTAssertEqual(result.dayparts.map(\.pulseCount), [2, 0, 1, 1])
        XCTAssertEqual(result.dayAnchoredPoints, 10)
        XCTAssertEqual(result.pulseOutsideWindow, 1)
        XCTAssertTrue(result.dayparts[0].line.contains(
            "晨（6–12时）：睡眠 45 天、步数 45 天、静息心率 0 天、HRV 0 天、把脉 2 次"))
        XCTAssertTrue(result.dayparts[0].line.contains(
            "时段只核对分布，不判可归档"))
        XCTAssertTrue(result.dayparts[3].line.contains(
            "夜（0–6时）：睡眠 0 天、步数 0 天、静息心率 0 天、HRV 0 天、把脉 1 次"))
        XCTAssertTrue(result.summaryLine.contains(
            "记录最集中在晨（6–12时）（45 天至少一类有记录），把脉共 4 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("把脉次数带真实测量时刻"))
    }

    // MARK: 锚点-only 与空态

    func testAnchoredOnlyAndEmpty() {
        // 真实页面形状：四类各 15 个零点日汇总锚点，无带时刻
        // 记录点——百分比全 nil、明示暂不能判断、不算夜间。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 9, 19, hour: 0), days: 15, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase11
            .completenessDaypartCalendar(inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.dayparts.map(\.completenessPercent),
                       [nil, nil, nil, nil])
        XCTAssertEqual(completeness.timestampedPoints, 0)
        XCTAssertEqual(completeness.dayAnchoredPoints, 60)
        XCTAssertTrue(completeness.dayparts[3].line.contains(
            "暂无带时刻的记录点，暂不能判断该时段完整度"))
        XCTAssertTrue(completeness.dayparts[3].line.contains(
            "日汇总点无时段信息，不算夜间记录"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "暂无带时刻的记录点，暂不能判断时段分布"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "这不等于没有记录，更不等于夜间测的"))

        let archive = ReportDeepeningPhase11.archiveDaypartCalendar(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.dayparts.map(\.recordedDays), [0, 0, 0, 0])
        XCTAssertEqual(archive.dayparts.map(\.pulseCount), [0, 0, 0, 0])
        XCTAssertTrue(archive.dayparts[0].line.contains(
            "暂不能判断该时段归档构成"))
        XCTAssertTrue(archive.summaryLine.contains(
            "暂不能判断各时段归档构成"))
        XCTAssertTrue(archive.summaryLine.contains("暂无不等于正常"))

        let empty = ReportDeepeningPhase11.completenessDaypartCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.dayparts.map(\.completenessPercent),
                       [nil, nil, nil, nil])
        XCTAssertEqual(empty.dayAnchoredPoints, 0)
        XCTAssertTrue(empty.summaryLine.contains("暂不能判断时段分布"))
    }

    // MARK: 时段与窗口边界

    func testDaypartAndWindowBoundaries() {
        // 步数：9/19 6:00 晨（窗口首日）、12:00 午、18:00 晚、
        // 次日 0:30 夜、0:00 锚点；9/18 窗口外、12/18 今天、
        // 12/19 未来单列；0 值与 NaN 剔除不计数。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2026, 9, 19, hour: 6), value: 8000),
            .init(date: date(2026, 9, 19, hour: 12), value: 8000),
            .init(date: date(2026, 9, 19, hour: 18), value: 8000),
            .init(date: date(2026, 9, 20, hour: 0, minute: 30), value: 8000),
            .init(date: date(2026, 9, 20, hour: 0), value: 8000),
            .init(date: date(2026, 9, 18, hour: 8), value: 8000),
            .init(date: date(2026, 12, 18, hour: 8), value: 8000),
            .init(date: date(2026, 12, 19, hour: 8), value: 8000),
            .init(date: date(2026, 9, 21, hour: 8), value: 0),
            .init(date: date(2026, 9, 22, hour: 8), value: .nan),
        ]
        let result = ReportDeepeningPhase11.completenessDaypartCalendar(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.dayparts.map(\.categoryDays), [1, 1, 1, 1])
        XCTAssertEqual(result.dayparts.map(\.recordedDays), [1, 1, 1, 1])
        XCTAssertEqual(result.timestampedPoints, 4)
        XCTAssertEqual(result.dayAnchoredPoints, 1)
        XCTAssertEqual(result.outsideWindowPoints, 3)
    }
}
