import XCTest
@testable import HealthCore

final class ReportDeepeningPhase12Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核；近 90 个完整日
    /// 窗口为 2026-09-19 至 2026-12-17，工作日 64 天、
    /// 周末 26 天，今天不进窗口）。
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
    /// 静息心率/HRV 各自 2026-09-19 起 45 天（工作日 31、
    /// 周末 14）；步数另加窗口外 3 个（窗口前/今天/未来）。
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

    // MARK: 完整度工作日周末

    func testCompletenessWeekdayWeekendCalendar() {
        // 类·天工作日 64×2+31×2=190/256=74.2%→74%，
        // 周末 26×2+14×2=80/104=76.9%→77%，
        // 未四舍五入相差 2.7 个百分点周末高。
        let result = ReportDeepeningPhase12
            .completenessWeekdayWeekendCalendar(
                sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.sides.count, 2)
        XCTAssertEqual(result.sides.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.sides.map(\.categoryDays), [190, 80])
        XCTAssertEqual(result.sides.map(\.possibleCategoryDays), [256, 104])
        XCTAssertEqual(result.sides.map(\.completenessPercent), [74, 77])
        XCTAssertEqual(result.sides.map(\.recordedDays), [64, 26])
        XCTAssertEqual(result.windowPoints, 270)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.sides[0].line.contains(
            "工作日（周一至周五）：完整度 74%（记录 190/256 类·天，64/64 天至少一类有记录）"))
        XCTAssertTrue(result.sides[1].line.contains(
            "周末（周六、周日）：完整度 77%（记录 80/104 类·天，26/26 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "工作日 74%、周末 77%，周末高 2.7 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("类·天不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("法定节假日与调休不识别"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入"))
        XCTAssertTrue(result.note.contains("覆盖低不等于不正常"))
    }

    // MARK: 归档工作日周末

    func testArchiveWeekdayWeekendCalendar() {
        // 同样本加把脉：工作日 2 次（10/1 周四、10/2 周五）、
        // 周末 2 次（10/3 周六、10/4 周日）、今天 1 次窗口外。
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
        let result = ReportDeepeningPhase12.archiveWeekdayWeekendCalendar(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.sides.count, 2)
        XCTAssertEqual(result.sides.map(\.sleepDays), [64, 26])
        XCTAssertEqual(result.sides.map(\.stepsDays), [64, 26])
        XCTAssertEqual(result.sides.map(\.restingDays), [31, 14])
        XCTAssertEqual(result.sides.map(\.hrvDays), [31, 14])
        XCTAssertEqual(result.sides.map(\.recordedDays), [64, 26])
        XCTAssertEqual(result.sides.map(\.pulseCount), [2, 2])
        XCTAssertEqual(result.pulseOutsideWindow, 1)
        XCTAssertTrue(result.sides[0].line.contains(
            "工作日（周一至周五）：睡眠 64 天、步数 64 天、静息心率 31 天、HRV 31 天、把脉 2 次"))
        XCTAssertTrue(result.sides[0].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "工作日 64/64 天、周末 26/26 天至少一类有记录，把脉共 4 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分边"))
    }

    // MARK: 锚点按归日计入与空态

    func testAnchoredCountedByDayAndEmpty() {
        // 真实页面形状：四类各 15 个零点日汇总锚点
        // （工作日 10 天、周末 5 天）——本期按归日计入，
        // 类·天 [40, 20]，完整度 40/256=15.6%→16%、
        // 20/104=19.2%→19%。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 9, 19), days: 15, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase12
            .completenessWeekdayWeekendCalendar(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.sides.map(\.categoryDays), [40, 20])
        XCTAssertEqual(completeness.sides.map(\.completenessPercent),
                       [16, 19])
        XCTAssertEqual(completeness.sides.map(\.recordedDays), [10, 5])
        XCTAssertEqual(completeness.windowPoints, 60)
        XCTAssertTrue(completeness.summaryLine.contains(
            "工作日 16%、周末 19%"))

        let archive = ReportDeepeningPhase12.archiveWeekdayWeekendCalendar(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.sides.map(\.sleepDays), [10, 5])
        XCTAssertEqual(archive.sides.map(\.recordedDays), [10, 5])

        let empty = ReportDeepeningPhase12
            .completenessWeekdayWeekendCalendar(
                .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.sides.map(\.completenessPercent), [nil, nil])
        XCTAssertTrue(empty.sides[0].line.contains(
            "暂无记录，暂不能判断该边完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断工作日与周末完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase12
            .archiveWeekdayWeekendCalendar(
                .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.sides[1].line.contains(
            "暂不能判断该边归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 星期与窗口边界

    func testWeekdayAndWindowBoundaries() {
        // 步数：9/19 周六窗口首日周末、12/11 周五 23:59 与
        // 12/14 周一 0:00 工作日、12/12 周六 0:00 与
        // 12/13 周日 23:59 周末；9/18 窗口外、12/18 今天、
        // 12/19 未来单列；0 值与 NaN 剔除不计数。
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
        let result = ReportDeepeningPhase12
            .completenessWeekdayWeekendCalendar(
                .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.sides.map(\.categoryDays), [2, 3])
        XCTAssertEqual(result.sides.map(\.recordedDays), [2, 3])
        XCTAssertEqual(result.sides.map(\.daysInWindow), [64, 26])
        XCTAssertEqual(result.windowPoints, 5)
        XCTAssertEqual(result.outsideWindowPoints, 3)
    }
}
