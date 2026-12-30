import XCTest
@testable import HealthCore

final class ReportDeepeningPhase36Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 Python 核；近147天为
    /// 2026-07-24 至 2026-12-17，此前147天为
    /// 2026-02-27 至 2026-07-23，今天不进任一段）。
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

    /// 睡眠/步数各 294 天零点日汇总锚点（2026-02-27 起，
    /// 两段各 147 天、按归日计入）、静息心率/HRV 各近147天
    /// 147 天（2026-07-24 起）；步数另加窗口之前/今天/
    /// 未来各 1 个。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2026, 2, 27, 0, 0), days: 294, value: 8000)
        steps.append(.init(date: date(2026, 2, 26, 0, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 18, 8, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 19, 0, 0), value: 8000))
        return .init(
            sleepHours: series(from: date(2026, 2, 27, 0, 0), days: 294, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 7, 24, 0, 0), days: 147, value: 60),
            hrvSDNN: series(from: date(2026, 7, 24, 0, 0), days: 147, value: 45))
    }

    // MARK: 完整度近147天对照

    func testCompletenessRolling147() {
        // 近147天四类齐全类·天 588/588 完整度 100%；
        // 此前147天只有睡眠/步数两类类·天 294/588
        // 完整度 50%；未四舍五入相差高 50.0 个百分点。
        // 逐条核：窗口点 294×2+147×2=882，窗口之前/
        // 今天/未来各 1。
        let result = ReportDeepeningPhase36.completenessRolling147(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.label),
                       ["近147天", "此前147天"])
        XCTAssertEqual(result.segments.map(\.daysInSegment), [147, 147])
        XCTAssertEqual(result.segments.map(\.categoryDays), [588, 294])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [588, 588])
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [100, 50])
        XCTAssertEqual(result.segments.map(\.recordedDays), [147, 147])
        XCTAssertEqual(result.windowPoints, 882)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近147天：完整度 100%（记录 588/588 类·天，147/147 天至少一类有记录）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前147天：完整度 50%（记录 294/588 类·天，147/147 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近147天比此前147天高 50.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 147 天约二十一周，占比仍可能被连续十八十九周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度低只说明记录少、不等于身体差"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不按自然周切分"))
        XCTAssertTrue(result.note.contains(
            "窗口长于三十五期近140天对照与十五期近30天对照"))
        XCTAssertTrue(result.note.contains("比 140 天窗稍稳、比 30 天窗记录更多但更不贴近最近"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入所在段"))
        XCTAssertTrue(result.note.contains("睡眠只读近 186 天"))
        XCTAssertTrue(result.note.contains("294 天对照窗此前段最前面 108 天睡眠可能读不到、此前段完整度可能低估"))
    }

    // MARK: 归档近147天对照

    func testArchiveRolling147() {
        // 同样本加把脉：近147天 2 次、此前147天 1 次，
        // 窗口之前/今天/未来各 1 次单列。
        var inputs = sampleInputs()
        inputs = .init(
            sleepHours: inputs.sleepHours, steps: inputs.steps,
            restingHeartRate: inputs.restingHeartRate,
            hrvSDNN: inputs.hrvSDNN,
            pulseSessions: [
                .init(date: date(2026, 12, 5, 8, 0)),
                .init(date: date(2026, 12, 17, 23, 0)),
                .init(date: date(2026, 2, 27, 0, 0)),
                .init(date: date(2026, 2, 26, 20, 0)),
                .init(date: date(2026, 12, 18, 8, 0)),
                .init(date: date(2026, 12, 19, 8, 0)),
            ])
        let result = ReportDeepeningPhase36.archiveRolling147(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.sleepDays), [147, 147])
        XCTAssertEqual(result.segments.map(\.stepsDays), [147, 147])
        XCTAssertEqual(result.segments.map(\.restingDays), [147, 0])
        XCTAssertEqual(result.segments.map(\.hrvDays), [147, 0])
        XCTAssertEqual(result.segments.map(\.recordedDays), [147, 147])
        XCTAssertEqual(result.segments.map(\.pulseCount), [2, 1])
        XCTAssertEqual(result.windowPoints, 882)
        XCTAssertEqual(result.pulseBeforeWindow, 1)
        XCTAssertEqual(result.pulseToday, 1)
        XCTAssertEqual(result.pulseFuture, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近147天：睡眠 147 天、步数 147 天、静息心率 147 天、HRV 147 天、把脉 2 次"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前147天：睡眠 147 天、步数 147 天、静息心率 0 天、HRV 0 天、把脉 1 次"))
        XCTAssertTrue(result.segments[0].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "近147天147/147 天、此前147天147/147 天至少一类有记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "把脉近147天 2 次、此前147天 1 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("窗口长于三十五期近140天"))
        XCTAssertTrue(result.note.contains("每段 147 天约二十一周"))
        XCTAssertTrue(result.note.contains("连续十八十九周的记录左右"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分段"))
        XCTAssertTrue(result.note.contains("294 天对照窗此前段最前面 108 天睡眠可能读不到、此前段归档构成可能低估"))
    }

    // MARK: 锚点按归日计入、单段无记录与空态

    func testAnchoredCountedByDaySingleSegmentAndEmpty() {
        // 真实页面形状：四类各 148 个零点日汇总锚点
        // （2026-07-23 起，此前147天 1 天、近147天 147 天）
        // ——本期按归日计入，类·天近147天 588、此前147天
        // 4，完整度 100% 与 4/588=0.7%→1%，未四舍五入
        // 相差高 99.3 个百分点。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 7, 23, 0, 0), days: 148, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase36
            .completenessRolling147(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [588, 4])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [100, 1])
        XCTAssertEqual(completeness.segments.map(\.recordedDays),
                       [147, 1])
        XCTAssertEqual(completeness.windowPoints, 592)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近147天比此前147天高 99.3 个百分点"))

        let archive = ReportDeepeningPhase36.archiveRolling147(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.sleepDays), [147, 1])
        XCTAssertEqual(archive.segments.map(\.recordedDays), [147, 1])

        // 只有近147天有记录：此前147天百分比 nil 不填零，
        // 明说不能对照、不报相差。
        let recentOnly = ReportDeepeningPhase36
            .completenessRolling147(
                .init(steps: series(
                    from: date(2026, 7, 24, 0, 0), days: 147, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.categoryDays), [147, 0])
        XCTAssertEqual(recentOnly.segments.map(\.completenessPercent),
                       [25, nil])
        XCTAssertTrue(recentOnly.segments[1].line.contains(
            "此前147天：暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前147天暂无记录，两段不能对照，不报相差"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))

        let recentOnlyArchive = ReportDeepeningPhase36
            .archiveRolling147(
                .init(steps: series(
                    from: date(2026, 7, 24, 0, 0), days: 147, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertTrue(recentOnlyArchive.segments[1].line.contains(
            "此前147天：暂无记录，把脉 0 次"))
        XCTAssertTrue(recentOnlyArchive.summaryLine.contains(
            "此前147天暂无记录，两段不能对照"))

        let empty = ReportDeepeningPhase36.completenessRolling147(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertTrue(empty.segments[0].line.contains(
            "暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断两段完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase36.archiveRolling147(
            .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.segments[1].line.contains(
            "暂不能判断该段归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 段与窗口边界

    func testSegmentAndWindowBoundaries() {
        // 步数逐条核落点：2026-02-26 23:59 窗口之前、
        // 02-27 0:00 此前147天首日、02-28 0:00 与
        // 07-23 23:59 此前147天末日、07-24 0:00 近147天
        // 首日、07-25 0:00 与 12-17 23:59 近147天末日、12-18 0:00 今天、12-18 20:00
        // 未来（晚于 now）；0 值与 NaN 剔除不计数。
        // 两段各 3 类·天，完整度各 3/588=0.5%→1%，相同。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2026, 2, 26, 23, 59), value: 8000),
            .init(date: date(2026, 2, 27, 0, 0), value: 8000),
            .init(date: date(2026, 2, 28, 0, 0), value: 8000),
            .init(date: date(2026, 7, 23, 23, 59), value: 8000),
            .init(date: date(2026, 7, 24, 0, 0), value: 8000),
            .init(date: date(2026, 7, 25, 0, 0), value: 8000),
            .init(date: date(2026, 12, 17, 23, 59), value: 8000),
            .init(date: date(2026, 12, 18, 0, 0), value: 8000),
            .init(date: date(2026, 12, 18, 20, 0), value: 8000),
            .init(date: date(2026, 12, 10, 0, 0), value: 0),
            .init(date: date(2026, 11, 10, 0, 0), value: .nan),
        ]
        let result = ReportDeepeningPhase36.completenessRolling147(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.completenessPercent), [1, 1])
        XCTAssertEqual(result.windowPoints, 6)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.summaryLine.contains("两段完整度相同"))

        let archive = ReportDeepeningPhase36.archiveRolling147(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.stepsDays), [3, 3])
        XCTAssertTrue(archive.summaryLine.contains(
            "近147天3/147 天、此前147天3/147 天至少一类有记录"))
    }
}
