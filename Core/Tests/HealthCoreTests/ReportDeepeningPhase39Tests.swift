import XCTest
@testable import HealthCore

final class ReportDeepeningPhase39Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 Python 核；近168天为
    /// 2026-07-03 至 2026-12-17，此前168天为
    /// 2026-01-16 至 2026-07-02，今天不进任一段）。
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

    /// 睡眠/步数各 336 天零点日汇总锚点（2026-01-16 起，
    /// 两段各 168 天、按归日计入）、静息心率/HRV 各近168天
    /// 168 天（2026-07-03 起）；步数另加窗口之前/今天/
    /// 未来各 1 个。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2026, 1, 16, 0, 0), days: 336, value: 8000)
        steps.append(.init(date: date(2026, 1, 15, 0, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 18, 8, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 19, 0, 0), value: 8000))
        return .init(
            sleepHours: series(from: date(2026, 1, 16, 0, 0), days: 336, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 7, 3, 0, 0), days: 168, value: 60),
            hrvSDNN: series(from: date(2026, 7, 3, 0, 0), days: 168, value: 45))
    }

    // MARK: 完整度近168天对照

    func testCompletenessRolling168() {
        // 近168天四类齐全类·天 672/672 完整度 100%；
        // 此前168天只有睡眠/步数两类类·天 336/672
        // 完整度 50%；未四舍五入相差高 50.0 个百分点。
        // 逐条核：窗口点 336×2+168×2=1008，窗口之前/
        // 今天/未来各 1。
        let result = ReportDeepeningPhase39.completenessRolling168(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.label),
                       ["近168天", "此前168天"])
        XCTAssertEqual(result.segments.map(\.daysInSegment), [168, 168])
        XCTAssertEqual(result.segments.map(\.categoryDays), [672, 336])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [672, 672])
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [100, 50])
        XCTAssertEqual(result.segments.map(\.recordedDays), [168, 168])
        XCTAssertEqual(result.windowPoints, 1008)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近168天：完整度 100%（记录 672/672 类·天，168/168 天至少一类有记录）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前168天：完整度 50%（记录 336/672 类·天，168/168 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近168天比此前168天高 50.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 168 天约二十四周，占比仍可能被连续二十一二十二周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度低只说明记录少、不等于身体差"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不按自然周切分"))
        XCTAssertTrue(result.note.contains(
            "窗口长于三十八期近161天对照与十五期近30天对照"))
        XCTAssertTrue(result.note.contains("比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入所在段"))
        XCTAssertTrue(result.note.contains("睡眠只读近 186 天"))
        XCTAssertTrue(result.note.contains("336 天对照窗此前段最前面 150 天睡眠可能读不到、此前段完整度可能低估"))
    }

    // MARK: 归档近168天对照

    func testArchiveRolling168() {
        // 同样本加把脉：近168天 2 次、此前168天 1 次，
        // 窗口之前/今天/未来各 1 次单列。
        var inputs = sampleInputs()
        inputs = .init(
            sleepHours: inputs.sleepHours, steps: inputs.steps,
            restingHeartRate: inputs.restingHeartRate,
            hrvSDNN: inputs.hrvSDNN,
            pulseSessions: [
                .init(date: date(2026, 12, 5, 8, 0)),
                .init(date: date(2026, 12, 17, 23, 0)),
                .init(date: date(2026, 1, 16, 0, 0)),
                .init(date: date(2026, 1, 15, 20, 0)),
                .init(date: date(2026, 12, 18, 8, 0)),
                .init(date: date(2026, 12, 19, 8, 0)),
            ])
        let result = ReportDeepeningPhase39.archiveRolling168(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.sleepDays), [168, 168])
        XCTAssertEqual(result.segments.map(\.stepsDays), [168, 168])
        XCTAssertEqual(result.segments.map(\.restingDays), [168, 0])
        XCTAssertEqual(result.segments.map(\.hrvDays), [168, 0])
        XCTAssertEqual(result.segments.map(\.recordedDays), [168, 168])
        XCTAssertEqual(result.segments.map(\.pulseCount), [2, 1])
        XCTAssertEqual(result.windowPoints, 1008)
        XCTAssertEqual(result.pulseBeforeWindow, 1)
        XCTAssertEqual(result.pulseToday, 1)
        XCTAssertEqual(result.pulseFuture, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近168天：睡眠 168 天、步数 168 天、静息心率 168 天、HRV 168 天、把脉 2 次"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前168天：睡眠 168 天、步数 168 天、静息心率 0 天、HRV 0 天、把脉 1 次"))
        XCTAssertTrue(result.segments[0].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "近168天168/168 天、此前168天168/168 天至少一类有记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "把脉近168天 2 次、此前168天 1 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("窗口长于三十八期近161天"))
        XCTAssertTrue(result.note.contains("每段 168 天约二十四周"))
        XCTAssertTrue(result.note.contains("连续二十一二十二周的记录左右"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分段"))
        XCTAssertTrue(result.note.contains("336 天对照窗此前段最前面 150 天睡眠可能读不到、此前段归档构成可能低估"))
    }

    // MARK: 锚点按归日计入、单段无记录与空态

    func testAnchoredCountedByDaySingleSegmentAndEmpty() {
        // 真实页面形状：四类各 169 个零点日汇总锚点
        // （2026-07-02 起，此前168天 1 天、近168天 168 天）
        // ——本期按归日计入，类·天近168天 672、此前168天
        // 4，完整度 100% 与 4/672=0.6%→1%，未四舍五入
        // 相差高 99.4 个百分点。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 7, 2, 0, 0), days: 169, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase39
            .completenessRolling168(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [672, 4])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [100, 1])
        XCTAssertEqual(completeness.segments.map(\.recordedDays),
                       [168, 1])
        XCTAssertEqual(completeness.windowPoints, 676)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近168天比此前168天高 99.4 个百分点"))

        let archive = ReportDeepeningPhase39.archiveRolling168(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.sleepDays), [168, 1])
        XCTAssertEqual(archive.segments.map(\.recordedDays), [168, 1])

        // 只有近168天有记录：此前168天百分比 nil 不填零，
        // 明说不能对照、不报相差。
        let recentOnly = ReportDeepeningPhase39
            .completenessRolling168(
                .init(steps: series(
                    from: date(2026, 7, 3, 0, 0), days: 168, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.categoryDays), [168, 0])
        XCTAssertEqual(recentOnly.segments.map(\.completenessPercent),
                       [25, nil])
        XCTAssertTrue(recentOnly.segments[1].line.contains(
            "此前168天：暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前168天暂无记录，两段不能对照，不报相差"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))

        let recentOnlyArchive = ReportDeepeningPhase39
            .archiveRolling168(
                .init(steps: series(
                    from: date(2026, 7, 3, 0, 0), days: 168, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertTrue(recentOnlyArchive.segments[1].line.contains(
            "此前168天：暂无记录，把脉 0 次"))
        XCTAssertTrue(recentOnlyArchive.summaryLine.contains(
            "此前168天暂无记录，两段不能对照"))

        let empty = ReportDeepeningPhase39.completenessRolling168(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertTrue(empty.segments[0].line.contains(
            "暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断两段完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase39.archiveRolling168(
            .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.segments[1].line.contains(
            "暂不能判断该段归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 段与窗口边界

    func testSegmentAndWindowBoundaries() {
        // 步数逐条核落点：2026-01-15 23:59 窗口之前、
        // 01-16 0:00 此前168天首日、01-17 0:00 与
        // 07-02 23:59 此前168天末日、07-03 0:00 近168天
        // 首日、07-04 0:00 与 12-17 23:59 近168天末日、12-18 0:00 今天、12-18 20:00
        // 未来（晚于 now）；0 值与 NaN 剔除不计数。
        // 两段各 3 类·天，完整度各 3/672=0.4%→0%（四舍五入），相同。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2026, 1, 15, 23, 59), value: 8000),
            .init(date: date(2026, 1, 16, 0, 0), value: 8000),
            .init(date: date(2026, 1, 17, 0, 0), value: 8000),
            .init(date: date(2026, 7, 2, 23, 59), value: 8000),
            .init(date: date(2026, 7, 3, 0, 0), value: 8000),
            .init(date: date(2026, 7, 4, 0, 0), value: 8000),
            .init(date: date(2026, 12, 17, 23, 59), value: 8000),
            .init(date: date(2026, 12, 18, 0, 0), value: 8000),
            .init(date: date(2026, 12, 18, 20, 0), value: 8000),
            .init(date: date(2026, 12, 10, 0, 0), value: 0),
            .init(date: date(2026, 11, 10, 0, 0), value: .nan),
        ]
        let result = ReportDeepeningPhase39.completenessRolling168(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.completenessPercent), [0, 0])
        XCTAssertEqual(result.windowPoints, 6)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.summaryLine.contains("两段完整度相同"))

        let archive = ReportDeepeningPhase39.archiveRolling168(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.stepsDays), [3, 3])
        XCTAssertTrue(archive.summaryLine.contains(
            "近168天3/168 天、此前168天3/168 天至少一类有记录"))
    }
}
