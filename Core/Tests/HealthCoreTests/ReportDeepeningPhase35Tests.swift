import XCTest
@testable import HealthCore

final class ReportDeepeningPhase35Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 Python 核；近140天为
    /// 2026-07-31 至 2026-12-17，此前140天为
    /// 2026-03-13 至 2026-07-30，今天不进任一段）。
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

    /// 睡眠/步数各 280 天零点日汇总锚点（2026-03-13 起，
    /// 两段各 140 天、按归日计入）、静息心率/HRV 各近140天
    /// 140 天（2026-07-31 起）；步数另加窗口之前/今天/
    /// 未来各 1 个。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2026, 3, 13, 0, 0), days: 280, value: 8000)
        steps.append(.init(date: date(2026, 3, 12, 0, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 18, 8, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 19, 0, 0), value: 8000))
        return .init(
            sleepHours: series(from: date(2026, 3, 13, 0, 0), days: 280, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 7, 31, 0, 0), days: 140, value: 60),
            hrvSDNN: series(from: date(2026, 7, 31, 0, 0), days: 140, value: 45))
    }

    // MARK: 完整度近140天对照

    func testCompletenessRolling140() {
        // 近140天四类齐全类·天 560/560 完整度 100%；
        // 此前140天只有睡眠/步数两类类·天 280/560
        // 完整度 50%；未四舍五入相差高 50.0 个百分点。
        // 逐条核：窗口点 280×2+140×2=840，窗口之前/
        // 今天/未来各 1。
        let result = ReportDeepeningPhase35.completenessRolling140(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.label),
                       ["近140天", "此前140天"])
        XCTAssertEqual(result.segments.map(\.daysInSegment), [140, 140])
        XCTAssertEqual(result.segments.map(\.categoryDays), [560, 280])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [560, 560])
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [100, 50])
        XCTAssertEqual(result.segments.map(\.recordedDays), [140, 140])
        XCTAssertEqual(result.windowPoints, 840)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近140天：完整度 100%（记录 560/560 类·天，140/140 天至少一类有记录）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前140天：完整度 50%（记录 280/560 类·天，140/140 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近140天比此前140天高 50.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 140 天约二十周，占比仍可能被连续十七十八周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度低只说明记录少、不等于身体差"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不按自然周切分"))
        XCTAssertTrue(result.note.contains(
            "窗口长于三十四期近133天对照与十五期近30天对照"))
        XCTAssertTrue(result.note.contains("比 133 天窗稍稳、比 30 天窗记录更多但更不贴近最近"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入所在段"))
        XCTAssertTrue(result.note.contains("睡眠只读近 186 天"))
        XCTAssertTrue(result.note.contains("280 天对照窗此前段最前面 94 天睡眠可能读不到、此前段完整度可能低估"))
    }

    // MARK: 归档近140天对照

    func testArchiveRolling140() {
        // 同样本加把脉：近140天 2 次、此前140天 1 次，
        // 窗口之前/今天/未来各 1 次单列。
        var inputs = sampleInputs()
        inputs = .init(
            sleepHours: inputs.sleepHours, steps: inputs.steps,
            restingHeartRate: inputs.restingHeartRate,
            hrvSDNN: inputs.hrvSDNN,
            pulseSessions: [
                .init(date: date(2026, 12, 5, 8, 0)),
                .init(date: date(2026, 12, 17, 23, 0)),
                .init(date: date(2026, 3, 13, 0, 0)),
                .init(date: date(2026, 3, 12, 20, 0)),
                .init(date: date(2026, 12, 18, 8, 0)),
                .init(date: date(2026, 12, 19, 8, 0)),
            ])
        let result = ReportDeepeningPhase35.archiveRolling140(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.sleepDays), [140, 140])
        XCTAssertEqual(result.segments.map(\.stepsDays), [140, 140])
        XCTAssertEqual(result.segments.map(\.restingDays), [140, 0])
        XCTAssertEqual(result.segments.map(\.hrvDays), [140, 0])
        XCTAssertEqual(result.segments.map(\.recordedDays), [140, 140])
        XCTAssertEqual(result.segments.map(\.pulseCount), [2, 1])
        XCTAssertEqual(result.windowPoints, 840)
        XCTAssertEqual(result.pulseBeforeWindow, 1)
        XCTAssertEqual(result.pulseToday, 1)
        XCTAssertEqual(result.pulseFuture, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近140天：睡眠 140 天、步数 140 天、静息心率 140 天、HRV 140 天、把脉 2 次"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前140天：睡眠 140 天、步数 140 天、静息心率 0 天、HRV 0 天、把脉 1 次"))
        XCTAssertTrue(result.segments[0].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "近140天140/140 天、此前140天140/140 天至少一类有记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "把脉近140天 2 次、此前140天 1 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("窗口长于三十四期近133天"))
        XCTAssertTrue(result.note.contains("每段 140 天约二十周"))
        XCTAssertTrue(result.note.contains("连续十七十八周的记录左右"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分段"))
        XCTAssertTrue(result.note.contains("280 天对照窗此前段最前面 94 天睡眠可能读不到、此前段归档构成可能低估"))
    }

    // MARK: 锚点按归日计入、单段无记录与空态

    func testAnchoredCountedByDaySingleSegmentAndEmpty() {
        // 真实页面形状：四类各 141 个零点日汇总锚点
        // （2026-07-30 起，此前140天 1 天、近140天 140 天）
        // ——本期按归日计入，类·天近140天 560、此前140天
        // 4，完整度 100% 与 4/560=0.7%→1%，未四舍五入
        // 相差高 99.3 个百分点。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 7, 30, 0, 0), days: 141, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase35
            .completenessRolling140(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [560, 4])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [100, 1])
        XCTAssertEqual(completeness.segments.map(\.recordedDays),
                       [140, 1])
        XCTAssertEqual(completeness.windowPoints, 564)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近140天比此前140天高 99.3 个百分点"))

        let archive = ReportDeepeningPhase35.archiveRolling140(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.sleepDays), [140, 1])
        XCTAssertEqual(archive.segments.map(\.recordedDays), [140, 1])

        // 只有近140天有记录：此前140天百分比 nil 不填零，
        // 明说不能对照、不报相差。
        let recentOnly = ReportDeepeningPhase35
            .completenessRolling140(
                .init(steps: series(
                    from: date(2026, 7, 31, 0, 0), days: 140, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.categoryDays), [140, 0])
        XCTAssertEqual(recentOnly.segments.map(\.completenessPercent),
                       [25, nil])
        XCTAssertTrue(recentOnly.segments[1].line.contains(
            "此前140天：暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前140天暂无记录，两段不能对照，不报相差"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))

        let recentOnlyArchive = ReportDeepeningPhase35
            .archiveRolling140(
                .init(steps: series(
                    from: date(2026, 7, 31, 0, 0), days: 140, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertTrue(recentOnlyArchive.segments[1].line.contains(
            "此前140天：暂无记录，把脉 0 次"))
        XCTAssertTrue(recentOnlyArchive.summaryLine.contains(
            "此前140天暂无记录，两段不能对照"))

        let empty = ReportDeepeningPhase35.completenessRolling140(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertTrue(empty.segments[0].line.contains(
            "暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断两段完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase35.archiveRolling140(
            .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.segments[1].line.contains(
            "暂不能判断该段归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 段与窗口边界

    func testSegmentAndWindowBoundaries() {
        // 步数逐条核落点：2026-03-12 23:59 窗口之前、
        // 03-13 0:00 此前140天首日、03-14 0:00 与
        // 07-30 23:59 此前140天末日、07-31 0:00 近140天
        // 首日、08-01 0:00 与 12-17 23:59 近140天末日、12-18 0:00 今天、12-18 20:00
        // 未来（晚于 now）；0 值与 NaN 剔除不计数。
        // 两段各 3 类·天，完整度各 3/560=0.5%→1%，相同。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2026, 3, 12, 23, 59), value: 8000),
            .init(date: date(2026, 3, 13, 0, 0), value: 8000),
            .init(date: date(2026, 3, 14, 0, 0), value: 8000),
            .init(date: date(2026, 7, 30, 23, 59), value: 8000),
            .init(date: date(2026, 7, 31, 0, 0), value: 8000),
            .init(date: date(2026, 8, 1, 0, 0), value: 8000),
            .init(date: date(2026, 12, 17, 23, 59), value: 8000),
            .init(date: date(2026, 12, 18, 0, 0), value: 8000),
            .init(date: date(2026, 12, 18, 20, 0), value: 8000),
            .init(date: date(2026, 12, 10, 0, 0), value: 0),
            .init(date: date(2026, 11, 10, 0, 0), value: .nan),
        ]
        let result = ReportDeepeningPhase35.completenessRolling140(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.completenessPercent), [1, 1])
        XCTAssertEqual(result.windowPoints, 6)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.summaryLine.contains("两段完整度相同"))

        let archive = ReportDeepeningPhase35.archiveRolling140(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.stepsDays), [3, 3])
        XCTAssertTrue(archive.summaryLine.contains(
            "近140天3/140 天、此前140天3/140 天至少一类有记录"))
    }
}
