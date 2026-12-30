import XCTest
@testable import HealthCore

final class ReportDeepeningPhase14Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核；近 365 个
    /// 完整日窗口为 2025-12-18 至 2026-12-17，一月至
    /// 十二月天数 31/28/31/30/31/30/31/31/30/31/30/31，
    /// 十二月由去年 12/18–12/31 的 14 天与今年
    /// 12/1–12/17 的 17 天合并，今天不进窗口）。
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

    /// 睡眠/步数各 365 天零点日汇总锚点（按归日计入）、
    /// 静息心率/HRV 各 2026 年一月至六月整月 181 天；
    /// 步数另加窗口外 3 个（窗口前/今天/未来）。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2025, 12, 18), days: 365, value: 8000)
        steps.append(.init(date: date(2025, 12, 17), value: 8000))
        steps.append(.init(date: date(2026, 12, 18), value: 8000))
        steps.append(.init(date: date(2026, 12, 19), value: 8000))
        return .init(
            sleepHours: series(from: date(2025, 12, 18), days: 365, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 1, 1), days: 181, value: 60),
            hrvSDNN: series(from: date(2026, 1, 1), days: 181, value: 45))
    }

    // MARK: 完整度月份

    func testCompletenessMonthCalendar() {
        // 一月至六月四类齐全类·天 [124,112,124,120,124,120]
        // 完整度 100%；七月至十二月只有睡眠/步数两类
        // 类·天 [62,62,60,62,60,62]、应有
        // [124,124,120,124,120,124] 完整度 50%；未四舍
        // 五入最高最低相差 50.0 个百分点，并列按一月至
        // 十二月列全。逐条核：窗口点 365×2+181×2=1092。
        let result = ReportDeepeningPhase14.completenessMonthCalendar(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 12)
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.categoryDays),
                       [124, 112, 124, 120, 124, 120,
                        62, 62, 60, 62, 60, 62])
        XCTAssertEqual(result.months.map(\.possibleCategoryDays),
                       [124, 112, 124, 120, 124, 120,
                        124, 124, 120, 124, 120, 124])
        XCTAssertEqual(result.months.map(\.completenessPercent),
                       [100, 100, 100, 100, 100, 100,
                        50, 50, 50, 50, 50, 50])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.windowPoints, 1092)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.months[0].line.contains(
            "一月：完整度 100%（记录 124/124 类·天，31/31 天至少一类有记录）"))
        XCTAssertTrue(result.months[11].line.contains(
            "十二月：完整度 50%（记录 62/124 类·天，31/31 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "最高一月、二月、三月、四月、五月、六月、"
                + "最低七月、八月、九月、十月、十一月、十二月，"
                + "相差 50.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("类·天不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度低只说明记录少、不等于身体差"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不同年份的同月合并"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入"))
        XCTAssertTrue(result.note.contains("睡眠只读近 186 天"))
    }

    // MARK: 归档月份

    func testArchiveMonthCalendar() {
        // 同样本加把脉：一月 1 次、六月 1 次、去年十二月
        // 与今年十二月各 1 次跨年合并为 2 次、今天 1 次
        // 窗口外。
        var inputs = sampleInputs()
        inputs = .init(
            sleepHours: inputs.sleepHours, steps: inputs.steps,
            restingHeartRate: inputs.restingHeartRate,
            hrvSDNN: inputs.hrvSDNN,
            pulseSessions: [
                .init(date: date(2026, 1, 10, hour: 8)),
                .init(date: date(2026, 6, 15, hour: 9)),
                .init(date: date(2025, 12, 20, hour: 20)),
                .init(date: date(2026, 12, 10, hour: 0)),
                .init(date: date(2026, 12, 18, hour: 8)),
            ])
        let result = ReportDeepeningPhase14.archiveMonthCalendar(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.months.count, 12)
        XCTAssertEqual(result.months.map(\.sleepDays),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.stepsDays),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.restingDays),
                       [31, 28, 31, 30, 31, 30, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(result.months.map(\.hrvDays),
                       [31, 28, 31, 30, 31, 30, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.pulseCount),
                       [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(result.pulseOutsideWindow, 1)
        XCTAssertTrue(result.months[11].line.contains(
            "十二月：睡眠 31 天、步数 31 天、静息心率 0 天、HRV 0 天、把脉 2 次"))
        XCTAssertTrue(result.months[11].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "365/365 天至少一类有记录，把脉共 4 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分月"))
    }

    // MARK: 锚点按归日计入与空态

    func testAnchoredCountedByDayAndEmpty() {
        // 真实页面形状：四类各 31 个零点日汇总锚点
        // （2025-12-18 起，十二月 14 天、一月 17 天）——
        // 本期按归日计入，类·天十二月 56、一月 68，
        // 完整度 56/124=45.2%→45%、68/124=54.8%→55%，
        // 二月至十一月 0%；最高一月、最低二月至十一月
        // 并列，相差 54.8 个百分点，缺月逐月点名。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2025, 12, 18), days: 31, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase14
            .completenessMonthCalendar(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.months.map(\.categoryDays),
                       [68, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 56])
        XCTAssertEqual(completeness.months.map(\.completenessPercent),
                       [55, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 45])
        XCTAssertEqual(completeness.months.map(\.recordedDays),
                       [17, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 14])
        XCTAssertEqual(completeness.windowPoints, 124)
        XCTAssertTrue(completeness.months[0].line.contains(
            "一月：完整度 55%（记录 68/124 类·天，17/31 天至少一类有记录）"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "最高一月、最低二月、三月、四月、五月、六月、"
                + "七月、八月、九月、十月、十一月，相差 54.8 个百分点"))
        XCTAssertTrue(completeness.summaryLine.contains(
            "二月、三月、四月、五月、六月、七月、八月、"
                + "九月、十月、十一月暂无记录"))

        let archive = ReportDeepeningPhase14.archiveMonthCalendar(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.months.map(\.sleepDays),
                       [17, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 14])
        XCTAssertEqual(archive.months.map(\.recordedDays),
                       [17, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 14])

        let empty = ReportDeepeningPhase14.completenessMonthCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.months.map(\.completenessPercent),
                       [nil, nil, nil, nil, nil, nil,
                        nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.months[0].line.contains(
            "暂无记录，暂不能判断该月完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断各月完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase14.archiveMonthCalendar(
            .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.months[11].line.contains(
            "暂不能判断该月归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 月份与窗口边界

    func testMonthAndWindowBoundaries() {
        // 步数逐条核落点：2025-12-18 窗口首日（十二月）、
        // 2025-12-31 23:59（十二月跨年合并）、
        // 2026-01-01 0:00（一月）、2026-02-28 23:59（二月）、
        // 2026-03-01 0:00（三月）、2026-12-17 23:59
        // 窗口末日（十二月）；2025-12-17 窗口外、
        // 2026-12-18 今天、2026-12-19 未来单列；
        // 0 值与 NaN 剔除不计数。四月至十一月缺月点名。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2025, 12, 18), value: 8000),
            .init(date: date(2025, 12, 31, hour: 23, minute: 59), value: 8000),
            .init(date: date(2026, 1, 1), value: 8000),
            .init(date: date(2026, 2, 28, hour: 23, minute: 59), value: 8000),
            .init(date: date(2026, 3, 1), value: 8000),
            .init(date: date(2026, 12, 17, hour: 23, minute: 59), value: 8000),
            .init(date: date(2025, 12, 17), value: 8000),
            .init(date: date(2026, 12, 18), value: 8000),
            .init(date: date(2026, 12, 19), value: 8000),
            .init(date: date(2026, 4, 15), value: 0),
            .init(date: date(2026, 5, 16), value: .nan),
        ]
        let result = ReportDeepeningPhase14.completenessMonthCalendar(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.months.map(\.categoryDays),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 3])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 3])
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.windowPoints, 6)
        XCTAssertEqual(result.outsideWindowPoints, 3)
        XCTAssertTrue(result.months[3].line.contains(
            "四月：近 365 个完整日里该月没有记录，完整度 0%"))
        XCTAssertTrue(result.summaryLine.contains(
            "四月、五月、六月、七月、八月、九月、十月、十一月暂无记录"))

        let archive = ReportDeepeningPhase14.archiveMonthCalendar(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(archive.months.map(\.stepsDays),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 3])
        XCTAssertTrue(archive.months[4].line.contains(
            "五月：该月暂无记录，把脉 0 次"))
        XCTAssertTrue(archive.summaryLine.contains(
            "四月、五月、六月、七月、八月、九月、十月、十一月暂无记录"))
    }
}
