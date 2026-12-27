import XCTest
@testable import HealthCore

final class ReportDeepeningPhase33Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 Python 核；近126天为
    /// 2026-08-14 至 2026-12-17，此前126天为
    /// 2026-04-10 至 2026-08-13，今天不进任一段）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    // 辅助函数无默认参数，调用逐项显式传全（145 教训）。
    private func date(_ year: Int, _ month: Int, _ day: Int,
                      _ hour: Int, _ minute: Int) -> Date {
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

    /// 睡眠/步数各 252 天零点日汇总锚点（2026-04-10 起，
    /// 两段各 126 天、按归日计入）、静息心率/HRV 各近126天
    /// 126 天（2026-08-14 起）；步数另加窗口之前/今天/
    /// 未来各 1 个。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2026, 4, 10, 0, 0), days: 252, value: 8000)
        steps.append(.init(date: date(2026, 4, 9, 0, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 18, 8, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 19, 0, 0), value: 8000))
        return .init(
            sleepHours: series(from: date(2026, 4, 10, 0, 0), days: 252, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 8, 14, 0, 0), days: 126, value: 60),
            hrvSDNN: series(from: date(2026, 8, 14, 0, 0), days: 126, value: 45))
    }

    // MARK: 完整度近126天对照

    func testCompletenessRolling126() {
        // 近126天四类齐全类·天 504/504 完整度 100%；
        // 此前126天只有睡眠/步数两类类·天 252/504
        // 完整度 50%；未四舍五入相差高 50.0 个百分点。
        // 逐条核：窗口点 252×2+126×2=756，窗口之前/
        // 今天/未来各 1（133 教训）。
        let result = ReportDeepeningPhase33.completenessRolling126(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.label),
                       ["近126天", "此前126天"])
        XCTAssertEqual(result.segments.map(\.daysInSegment), [126, 126])
        XCTAssertEqual(result.segments.map(\.categoryDays), [504, 252])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [504, 504])
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [100, 50])
        XCTAssertEqual(result.segments.map(\.recordedDays), [126, 126])
        XCTAssertEqual(result.windowPoints, 756)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近126天：完整度 100%（记录 504/504 类·天，126/126 天至少一类有记录）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前126天：完整度 50%（记录 252/504 类·天，126/126 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近126天比此前126天高 50.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 126 天约十八周，占比仍可能被连续十五十六周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度低只说明记录少、不等于身体差"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不按自然周切分"))
        XCTAssertTrue(result.note.contains(
            "窗口长于三十二期近119天对照与十五期近30天对照"))
        XCTAssertTrue(result.note.contains("比 119 天窗稍稳、比 30 天窗记录更多但更不贴近最近"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入所在段"))
        XCTAssertTrue(result.note.contains("睡眠只读近 186 天"))
        XCTAssertTrue(result.note.contains("252 天对照窗此前段最前面 66 天睡眠可能读不到、此前段完整度可能低估"))
    }

    // MARK: 归档近126天对照

    func testArchiveRolling126() {
        // 同样本加把脉：近126天 2 次、此前126天 1 次，
        // 窗口之前/今天/未来各 1 次单列。
        var inputs = sampleInputs()
        inputs = .init(
            sleepHours: inputs.sleepHours, steps: inputs.steps,
            restingHeartRate: inputs.restingHeartRate,
            hrvSDNN: inputs.hrvSDNN,
            pulseSessions: [
                .init(date: date(2026, 12, 5, 8, 0)),
                .init(date: date(2026, 12, 17, 23, 0)),
                .init(date: date(2026, 4, 10, 0, 0)),
                .init(date: date(2026, 4, 9, 20, 0)),
                .init(date: date(2026, 12, 18, 8, 0)),
                .init(date: date(2026, 12, 19, 8, 0)),
            ])
        let result = ReportDeepeningPhase33.archiveRolling126(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.sleepDays), [126, 126])
        XCTAssertEqual(result.segments.map(\.stepsDays), [126, 126])
        XCTAssertEqual(result.segments.map(\.restingDays), [126, 0])
        XCTAssertEqual(result.segments.map(\.hrvDays), [126, 0])
        XCTAssertEqual(result.segments.map(\.recordedDays), [126, 126])
        XCTAssertEqual(result.segments.map(\.pulseCount), [2, 1])
        XCTAssertEqual(result.windowPoints, 756)
        XCTAssertEqual(result.pulseBeforeWindow, 1)
        XCTAssertEqual(result.pulseToday, 1)
        XCTAssertEqual(result.pulseFuture, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近126天：睡眠 126 天、步数 126 天、静息心率 126 天、HRV 126 天、把脉 2 次"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前126天：睡眠 126 天、步数 126 天、静息心率 0 天、HRV 0 天、把脉 1 次"))
        XCTAssertTrue(result.segments[0].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "近126天126/126 天、此前126天126/126 天至少一类有记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "把脉近126天 2 次、此前126天 1 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("每段 126 天约十八周"))
        XCTAssertTrue(result.note.contains("连续十五十六周的记录左右"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分段"))
        XCTAssertTrue(result.note.contains("252 天对照窗此前段最前面 66 天睡眠可能读不到、此前段归档构成可能低估"))
    }

    // MARK: 锚点按归日计入、单段无记录与空态

    func testAnchoredCountedByDaySingleSegmentAndEmpty() {
        // 真实页面形状：四类各 127 个零点日汇总锚点
        // （2026-08-13 起，此前126天 1 天、近126天 126 天）
        // ——本期按归日计入，类·天近126天 504、此前126天
        // 4，完整度 100% 与 4/504=0.8%→1%，未四舍五入
        // 相差高 99.2 个百分点。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 8, 13, 0, 0), days: 127, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase33
            .completenessRolling126(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [504, 4])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [100, 1])
        XCTAssertEqual(completeness.segments.map(\.recordedDays),
                       [126, 1])
        XCTAssertEqual(completeness.windowPoints, 508)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近126天比此前126天高 99.2 个百分点"))

        let archive = ReportDeepeningPhase33.archiveRolling126(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.sleepDays), [126, 1])
        XCTAssertEqual(archive.segments.map(\.recordedDays), [126, 1])

        // 只有近126天有记录：此前126天百分比 nil 不填零，
        // 明说不能对照、不报相差。
        let recentOnly = ReportDeepeningPhase33
            .completenessRolling126(
                .init(steps: series(
                    from: date(2026, 8, 14, 0, 0), days: 126, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.categoryDays), [126, 0])
        XCTAssertEqual(recentOnly.segments.map(\.completenessPercent),
                       [25, nil])
        XCTAssertTrue(recentOnly.segments[1].line.contains(
            "此前126天：暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前126天暂无记录，两段不能对照，不报相差"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))

        let recentOnlyArchive = ReportDeepeningPhase33
            .archiveRolling126(
                .init(steps: series(
                    from: date(2026, 8, 14, 0, 0), days: 126, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertTrue(recentOnlyArchive.segments[1].line.contains(
            "此前126天：暂无记录，把脉 0 次"))
        XCTAssertTrue(recentOnlyArchive.summaryLine.contains(
            "此前126天暂无记录，两段不能对照"))

        let empty = ReportDeepeningPhase33.completenessRolling126(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertTrue(empty.segments[0].line.contains(
            "暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断两段完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase33.archiveRolling126(
            .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.segments[1].line.contains(
            "暂不能判断该段归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 段与窗口边界

    func testSegmentAndWindowBoundaries() {
        // 步数逐条核落点：2026-04-09 23:59 窗口之前、
        // 04-10 0:00 此前126天首日、04-11 0:00 与
        // 08-13 23:59 此前126天末日、08-14 0:00 近126天
        // 首日、08-15 0:00 与 12-17 23:59 近126天末日、12-18 0:00 今天、12-18 20:00
        // 未来（晚于 now）；0 值与 NaN 剔除不计数。
        // 两段各 3 类·天，完整度各 3/504=0.6%→1%，相同。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2026, 4, 9, 23, 59), value: 8000),
            .init(date: date(2026, 4, 10, 0, 0), value: 8000),
            .init(date: date(2026, 4, 11, 0, 0), value: 8000),
            .init(date: date(2026, 8, 13, 23, 59), value: 8000),
            .init(date: date(2026, 8, 14, 0, 0), value: 8000),
            .init(date: date(2026, 8, 15, 0, 0), value: 8000),
            .init(date: date(2026, 12, 17, 23, 59), value: 8000),
            .init(date: date(2026, 12, 18, 0, 0), value: 8000),
            .init(date: date(2026, 12, 18, 20, 0), value: 8000),
            .init(date: date(2026, 12, 10, 0, 0), value: 0),
            .init(date: date(2026, 11, 10, 0, 0), value: .nan),
        ]
        let result = ReportDeepeningPhase33.completenessRolling126(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.completenessPercent), [1, 1])
        XCTAssertEqual(result.windowPoints, 6)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.summaryLine.contains("两段完整度相同"))

        let archive = ReportDeepeningPhase33.archiveRolling126(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.stepsDays), [3, 3])
        XCTAssertTrue(archive.summaryLine.contains(
            "近126天3/126 天、此前126天3/126 天至少一类有记录"))
    }
}
