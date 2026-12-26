import XCTest
@testable import HealthCore

final class ReportDeepeningPhase30Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 Python 核；近105天为
    /// 2026-09-04 至 2026-12-17，此前105天为
    /// 2026-05-22 至 2026-09-03，今天不进任一段）。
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

    /// 睡眠/步数各 210 天零点日汇总锚点（2026-05-22 起，
    /// 两段各 105 天、按归日计入）、静息心率/HRV 各近105天
    /// 105 天（2026-09-04 起）；步数另加窗口之前/今天/
    /// 未来各 1 个。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2026, 5, 22, 0, 0), days: 210, value: 8000)
        steps.append(.init(date: date(2026, 5, 21, 0, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 18, 8, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 19, 0, 0), value: 8000))
        return .init(
            sleepHours: series(from: date(2026, 5, 22, 0, 0), days: 210, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 9, 4, 0, 0), days: 105, value: 60),
            hrvSDNN: series(from: date(2026, 9, 4, 0, 0), days: 105, value: 45))
    }

    // MARK: 完整度近105天对照

    func testCompletenessRolling105() {
        // 近105天四类齐全类·天 420/420 完整度 100%；
        // 此前105天只有睡眠/步数两类类·天 210/420
        // 完整度 50%；未四舍五入相差高 50.0 个百分点。
        // 逐条核：窗口点 210×2+105×2=630，窗口之前/
        // 今天/未来各 1（133 教训）。
        let result = ReportDeepeningPhase30.completenessRolling105(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.label),
                       ["近105天", "此前105天"])
        XCTAssertEqual(result.segments.map(\.daysInSegment), [105, 105])
        XCTAssertEqual(result.segments.map(\.categoryDays), [420, 210])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [420, 420])
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [100, 50])
        XCTAssertEqual(result.segments.map(\.recordedDays), [105, 105])
        XCTAssertEqual(result.windowPoints, 630)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近105天：完整度 100%（记录 420/420 类·天，105/105 天至少一类有记录）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前105天：完整度 50%（记录 210/420 类·天，105/105 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近105天比此前105天高 50.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 105 天约十五周，占比仍可能被连续十二十三周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度低只说明记录少、不等于身体差"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不按自然周切分"))
        XCTAssertTrue(result.note.contains(
            "窗口长于二十九期近98天对照与十五期近30天对照"))
        XCTAssertTrue(result.note.contains("比 98 天窗稍稳、比 30 天窗记录更多但更不贴近最近"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入所在段"))
        XCTAssertTrue(result.note.contains("睡眠只读近 186 天"))
        XCTAssertTrue(result.note.contains("210 天对照窗此前段最前面 24 天睡眠可能读不到、此前段完整度可能低估"))
    }

    // MARK: 归档近105天对照

    func testArchiveRolling105() {
        // 同样本加把脉：近105天 2 次、此前105天 1 次，
        // 窗口之前/今天/未来各 1 次单列。
        var inputs = sampleInputs()
        inputs = .init(
            sleepHours: inputs.sleepHours, steps: inputs.steps,
            restingHeartRate: inputs.restingHeartRate,
            hrvSDNN: inputs.hrvSDNN,
            pulseSessions: [
                .init(date: date(2026, 12, 5, 8, 0)),
                .init(date: date(2026, 12, 17, 23, 0)),
                .init(date: date(2026, 5, 22, 0, 0)),
                .init(date: date(2026, 5, 21, 20, 0)),
                .init(date: date(2026, 12, 18, 8, 0)),
                .init(date: date(2026, 12, 19, 8, 0)),
            ])
        let result = ReportDeepeningPhase30.archiveRolling105(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.sleepDays), [105, 105])
        XCTAssertEqual(result.segments.map(\.stepsDays), [105, 105])
        XCTAssertEqual(result.segments.map(\.restingDays), [105, 0])
        XCTAssertEqual(result.segments.map(\.hrvDays), [105, 0])
        XCTAssertEqual(result.segments.map(\.recordedDays), [105, 105])
        XCTAssertEqual(result.segments.map(\.pulseCount), [2, 1])
        XCTAssertEqual(result.windowPoints, 630)
        XCTAssertEqual(result.pulseBeforeWindow, 1)
        XCTAssertEqual(result.pulseToday, 1)
        XCTAssertEqual(result.pulseFuture, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近105天：睡眠 105 天、步数 105 天、静息心率 105 天、HRV 105 天、把脉 2 次"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前105天：睡眠 105 天、步数 105 天、静息心率 0 天、HRV 0 天、把脉 1 次"))
        XCTAssertTrue(result.segments[0].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "近105天105/105 天、此前105天105/105 天至少一类有记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "把脉近105天 2 次、此前105天 1 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("每段 105 天约十五周"))
        XCTAssertTrue(result.note.contains("连续十二十三周的记录左右"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分段"))
        XCTAssertTrue(result.note.contains("210 天对照窗此前段最前面 24 天睡眠可能读不到、此前段归档构成可能低估"))
    }

    // MARK: 锚点按归日计入、单段无记录与空态

    func testAnchoredCountedByDaySingleSegmentAndEmpty() {
        // 真实页面形状：四类各 106 个零点日汇总锚点
        // （2026-09-03 起，此前105天 1 天、近105天 105 天）
        // ——本期按归日计入，类·天近105天 420、此前105天
        // 4，完整度 100% 与 4/420=1.0%→1%，未四舍五入
        // 相差高 99.0 个百分点。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 9, 3, 0, 0), days: 106, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase30
            .completenessRolling105(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [420, 4])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [100, 1])
        XCTAssertEqual(completeness.segments.map(\.recordedDays),
                       [105, 1])
        XCTAssertEqual(completeness.windowPoints, 424)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近105天比此前105天高 99.0 个百分点"))

        let archive = ReportDeepeningPhase30.archiveRolling105(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.sleepDays), [105, 1])
        XCTAssertEqual(archive.segments.map(\.recordedDays), [105, 1])

        // 只有近105天有记录：此前105天百分比 nil 不填零，
        // 明说不能对照、不报相差。
        let recentOnly = ReportDeepeningPhase30
            .completenessRolling105(
                .init(steps: series(
                    from: date(2026, 9, 4, 0, 0), days: 105, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.categoryDays), [105, 0])
        XCTAssertEqual(recentOnly.segments.map(\.completenessPercent),
                       [25, nil])
        XCTAssertTrue(recentOnly.segments[1].line.contains(
            "此前105天：暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前105天暂无记录，两段不能对照，不报相差"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))

        let recentOnlyArchive = ReportDeepeningPhase30
            .archiveRolling105(
                .init(steps: series(
                    from: date(2026, 9, 4, 0, 0), days: 105, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertTrue(recentOnlyArchive.segments[1].line.contains(
            "此前105天：暂无记录，把脉 0 次"))
        XCTAssertTrue(recentOnlyArchive.summaryLine.contains(
            "此前105天暂无记录，两段不能对照"))

        let empty = ReportDeepeningPhase30.completenessRolling105(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertTrue(empty.segments[0].line.contains(
            "暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断两段完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase30.archiveRolling105(
            .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.segments[1].line.contains(
            "暂不能判断该段归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 段与窗口边界

    func testSegmentAndWindowBoundaries() {
        // 步数逐条核落点：2026-05-21 23:59 窗口之前、
        // 05-22 0:00 此前105天首日、05-23 0:00 与
        // 09-03 23:59 此前105天末日、09-04 0:00 近105天
        // 首日、09-05 0:00 与 12-17 23:59 近105天末日、12-18 0:00 今天、12-18 20:00
        // 未来（晚于 now）；0 值与 NaN 剔除不计数。
        // 两段各 3 类·天，完整度各 3/420=0.7%→1%，相同。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2026, 5, 21, 23, 59), value: 8000),
            .init(date: date(2026, 5, 22, 0, 0), value: 8000),
            .init(date: date(2026, 5, 23, 0, 0), value: 8000),
            .init(date: date(2026, 9, 3, 23, 59), value: 8000),
            .init(date: date(2026, 9, 4, 0, 0), value: 8000),
            .init(date: date(2026, 9, 5, 0, 0), value: 8000),
            .init(date: date(2026, 12, 17, 23, 59), value: 8000),
            .init(date: date(2026, 12, 18, 0, 0), value: 8000),
            .init(date: date(2026, 12, 18, 20, 0), value: 8000),
            .init(date: date(2026, 12, 10, 0, 0), value: 0),
            .init(date: date(2026, 11, 10, 0, 0), value: .nan),
        ]
        let result = ReportDeepeningPhase30.completenessRolling105(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 3])
        XCTAssertEqual(result.segments.map(\.completenessPercent), [1, 1])
        XCTAssertEqual(result.windowPoints, 6)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.summaryLine.contains("两段完整度相同"))

        let archive = ReportDeepeningPhase30.archiveRolling105(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.stepsDays), [3, 3])
        XCTAssertTrue(archive.summaryLine.contains(
            "近105天3/105 天、此前105天3/105 天至少一类有记录"))
    }
}
