import XCTest
@testable import HealthCore

final class ReportDeepeningPhase13Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核；近 90 个完整日
    /// 窗口为 2026-09-19 至 2026-12-17，周一至周日
    /// 13/13/13/13/12/13/13 天，今天不进窗口）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      hour: Int = 0, minute: Int = 0) -> Date {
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

    /// 睡眠/步数各 90 天零点日汇总锚点（按归日计入）、
    /// 静息心率/HRV 各自 2026-09-19 起 45 天（周一至周日
    /// 7/6/6/6/6/7/7 天）；步数另加窗口外 3 个
    /// （窗口前/今天/未来）。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2026, 9, 19), days: 90, value: 8000)
        steps.append(.init(date: date(2026, 9, 18), value: 8000))
        steps.append(.init(date: date(2026, 12, 18), value: 8000))
        steps.append(.init(date: date(2026, 12, 19), value: 8000))
        return .init(
            sleepHours: series(from: date(2026, 9, 19), days: 90, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 9, 19), days: 45, value: 60),
            hrvSDNN: series(from: date(2026, 9, 19), days: 45, value: 45))
    }

    // MARK: 完整度星期几

    func testCompletenessWeekdayCalendar() {
        // 类·天周一 13×2+7×2=40/52=76.9%→77%，周二至周四
        // 13×2+6×2=38/52=73.1%→73%，周五 12×2+6×2=36/48
        // =75%，周六/周日同周一 77%；未四舍五入最高最低
        // 相差 3.8 个百分点，并列按周一至周日列全。
        let result = ReportDeepeningPhase13.completenessWeekdayCalendar(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.days.count, 7)
        XCTAssertEqual(result.days.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.categoryDays),
                       [40, 38, 38, 38, 36, 40, 40])
        XCTAssertEqual(result.days.map(\.possibleCategoryDays),
                       [52, 52, 52, 52, 48, 52, 52])
        XCTAssertEqual(result.days.map(\.completenessPercent),
                       [77, 73, 73, 73, 75, 77, 77])
        XCTAssertEqual(result.days.map(\.recordedDays),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.windowPoints, 270)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.days[0].line.contains(
            "周一：完整度 77%（记录 40/52 类·天，13/13 天至少一类有记录）"))
        XCTAssertTrue(result.days[4].line.contains(
            "周五：完整度 75%（记录 36/48 类·天，12/12 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "最高周一、周六、周日、最低周二、周三、周四，相差 3.8 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("类·天不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("法定节假日与调休不识别"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入"))
        XCTAssertTrue(result.note.contains("覆盖低不等于不正常"))
    }

    // MARK: 归档星期几

    func testArchiveWeekdayCalendar() {
        // 同样本加把脉：周四/周五/周六/周日各 1 次
        // （10/1 周四、10/2 周五、10/3 周六、10/4 周日）、
        // 今天 1 次窗口外。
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
        let result = ReportDeepeningPhase13.archiveWeekdayCalendar(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.days.count, 7)
        XCTAssertEqual(result.days.map(\.sleepDays),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.stepsDays),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.restingDays),
                       [7, 6, 6, 6, 6, 7, 7])
        XCTAssertEqual(result.days.map(\.hrvDays),
                       [7, 6, 6, 6, 6, 7, 7])
        XCTAssertEqual(result.days.map(\.recordedDays),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.days.map(\.pulseCount),
                       [0, 0, 0, 1, 1, 1, 1])
        XCTAssertEqual(result.pulseOutsideWindow, 1)
        XCTAssertTrue(result.days[3].line.contains(
            "周四：睡眠 13 天、步数 13 天、静息心率 6 天、HRV 6 天、把脉 1 次"))
        XCTAssertTrue(result.days[3].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "90/90 天至少一类有记录，把脉共 4 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分星期"))
    }

    // MARK: 锚点按归日计入与空态

    func testAnchoredCountedByDayAndEmpty() {
        // 真实页面形状：四类各 15 个零点日汇总锚点
        // （周一至周日 2/2/2/2/2/3/2 天）——本期按归日
        // 计入，类·天 [8,8,8,8,8,12,8]，完整度
        // 8/52=15.4%→15%、周五 8/48=16.7%→17%、
        // 周六 12/52=23.1%→23%。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 9, 19), days: 15, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase13
            .completenessWeekdayCalendar(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.days.map(\.categoryDays),
                       [8, 8, 8, 8, 8, 12, 8])
        XCTAssertEqual(completeness.days.map(\.completenessPercent),
                       [15, 15, 15, 15, 17, 23, 15])
        XCTAssertEqual(completeness.days.map(\.recordedDays),
                       [2, 2, 2, 2, 2, 3, 2])
        XCTAssertEqual(completeness.windowPoints, 60)
        XCTAssertTrue(completeness.days[5].line.contains(
            "周六：完整度 23%（记录 12/52 类·天，3/13 天至少一类有记录）"))

        let archive = ReportDeepeningPhase13.archiveWeekdayCalendar(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.days.map(\.sleepDays),
                       [2, 2, 2, 2, 2, 3, 2])
        XCTAssertEqual(archive.days.map(\.recordedDays),
                       [2, 2, 2, 2, 2, 3, 2])

        let empty = ReportDeepeningPhase13.completenessWeekdayCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.days.map(\.completenessPercent),
                       [nil, nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.days[0].line.contains(
            "暂无记录，暂不能判断该星期完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断各星期完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase13.archiveWeekdayCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.days[6].line.contains(
            "暂不能判断该星期归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 星期与窗口边界

    func testWeekdayAndWindowBoundaries() {
        // 步数：9/19 周六窗口首日、12/11 周五 23:59、
        // 12/14 周一 0:00、12/12 周六 0:00、
        // 12/13 周日 23:59；9/18 窗口外、12/18 今天、
        // 12/19 未来单列；0 值与 NaN 剔除不计数。
        // 周二至周四缺天逐天点名。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2026, 9, 19), value: 8000),
            .init(date: date(2026, 12, 11, hour: 23, minute: 59), value: 8000),
            .init(date: date(2026, 12, 14), value: 8000),
            .init(date: date(2026, 12, 12), value: 8000),
            .init(date: date(2026, 12, 13, hour: 23, minute: 59), value: 8000),
            .init(date: date(2026, 9, 18), value: 8000),
            .init(date: date(2026, 12, 18), value: 8000),
            .init(date: date(2026, 12, 19), value: 8000),
            .init(date: date(2026, 12, 15), value: 0),
            .init(date: date(2026, 12, 16), value: .nan),
        ]
        let result = ReportDeepeningPhase13.completenessWeekdayCalendar(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.days.map(\.categoryDays),
                       [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(result.days.map(\.recordedDays),
                       [1, 0, 0, 0, 1, 2, 1])
        XCTAssertEqual(result.days.map(\.daysInWindow),
                       [13, 13, 13, 13, 12, 13, 13])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.days[1].line.contains(
            "周二：近 90 个完整日里该星期没有记录，完整度 0%"))
        XCTAssertTrue(result.summaryLine.contains(
            "周二、周三、周四暂无记录"))

        let archive = ReportDeepeningPhase13.archiveWeekdayCalendar(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(archive.days.map(\.stepsDays),
                       [1, 0, 0, 0, 1, 2, 1])
        XCTAssertTrue(archive.days[2].line.contains(
            "周三：该星期暂无记录，把脉 0 次"))
        XCTAssertTrue(archive.summaryLine.contains(
            "周二、周三、周四暂无记录"))
    }
}
