import XCTest
@testable import HealthCore

final class ReportDeepeningPhase22Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 Python 核；近49天为
    /// 2026-10-30 至 2026-12-17，此前49天为
    /// 2026-09-11 至 2026-10-29，今天不进任一段）。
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

    /// 睡眠/步数各 98 天零点日汇总锚点（2026-09-11 起，
    /// 两段各 49 天、按归日计入）、静息心率/HRV 各近49天
    /// 49 天（2026-10-30 起）；步数另加窗口之前/今天/
    /// 未来各 1 个。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2026, 9, 11, 0, 0), days: 98, value: 8000)
        steps.append(.init(date: date(2026, 9, 10, 0, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 18, 8, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 19, 0, 0), value: 8000))
        return .init(
            sleepHours: series(from: date(2026, 9, 11, 0, 0), days: 98, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 10, 30, 0, 0), days: 49, value: 60),
            hrvSDNN: series(from: date(2026, 10, 30, 0, 0), days: 49, value: 45))
    }

    // MARK: 完整度近49天对照

    func testCompletenessRolling49() {
        // 近49天四类齐全类·天 196/196 完整度 100%；
        // 此前49天只有睡眠/步数两类类·天 98/196
        // 完整度 50%；未四舍五入相差高 50.0 个百分点。
        // 逐条核：窗口点 98×2+49×2=294，窗口之前/
        // 今天/未来各 1（133 教训）。
        let result = ReportDeepeningPhase22.completenessRolling49(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.label),
                       ["近49天", "此前49天"])
        XCTAssertEqual(result.segments.map(\.daysInSegment), [49, 49])
        XCTAssertEqual(result.segments.map(\.categoryDays), [196, 98])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [196, 196])
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [100, 50])
        XCTAssertEqual(result.segments.map(\.recordedDays), [49, 49])
        XCTAssertEqual(result.windowPoints, 294)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近49天：完整度 100%（记录 196/196 类·天，49/49 天至少一类有记录）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前49天：完整度 50%（记录 98/196 类·天，49/49 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近49天比此前49天高 50.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "每段 49 天约七周，占比仍可能被连续四五周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度低只说明记录少、不等于身体差"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不按自然周切分"))
        XCTAssertTrue(result.note.contains(
            "窗口长于二十一期近42天对照与十五期近30天对照"))
        XCTAssertTrue(result.note.contains("比 42 天窗稍稳、比 30 天窗记录更多但略不贴近最近"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入所在段"))
        XCTAssertTrue(result.note.contains("睡眠只读近 186 天"))
        XCTAssertTrue(result.note.contains("近 98 个完整日都在读取窗内"))
    }

    // MARK: 归档近49天对照

    func testArchiveRolling49() {
        // 同样本加把脉：近49天 2 次、此前49天 1 次，
        // 窗口之前/今天/未来各 1 次单列。
        var inputs = sampleInputs()
        inputs = .init(
            sleepHours: inputs.sleepHours, steps: inputs.steps,
            restingHeartRate: inputs.restingHeartRate,
            hrvSDNN: inputs.hrvSDNN,
            pulseSessions: [
                .init(date: date(2026, 12, 5, 8, 0)),
                .init(date: date(2026, 12, 17, 23, 0)),
                .init(date: date(2026, 9, 11, 0, 0)),
                .init(date: date(2026, 9, 10, 20, 0)),
                .init(date: date(2026, 12, 18, 8, 0)),
                .init(date: date(2026, 12, 19, 8, 0)),
            ])
        let result = ReportDeepeningPhase22.archiveRolling49(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.sleepDays), [49, 49])
        XCTAssertEqual(result.segments.map(\.stepsDays), [49, 49])
        XCTAssertEqual(result.segments.map(\.restingDays), [49, 0])
        XCTAssertEqual(result.segments.map(\.hrvDays), [49, 0])
        XCTAssertEqual(result.segments.map(\.recordedDays), [49, 49])
        XCTAssertEqual(result.segments.map(\.pulseCount), [2, 1])
        XCTAssertEqual(result.windowPoints, 294)
        XCTAssertEqual(result.pulseBeforeWindow, 1)
        XCTAssertEqual(result.pulseToday, 1)
        XCTAssertEqual(result.pulseFuture, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近49天：睡眠 49 天、步数 49 天、静息心率 49 天、HRV 49 天、把脉 2 次"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前49天：睡眠 49 天、步数 49 天、静息心率 0 天、HRV 0 天、把脉 1 次"))
        XCTAssertTrue(result.segments[0].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "近49天49/49 天、此前49天49/49 天至少一类有记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "把脉近49天 2 次、此前49天 1 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("每段 49 天约七周"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分段"))
    }

    // MARK: 锚点按归日计入、单段无记录与空态

    func testAnchoredCountedByDaySingleSegmentAndEmpty() {
        // 真实页面形状：四类各 50 个零点日汇总锚点
        // （2026-10-29 起，此前49天 1 天、近49天 49 天）
        // ——本期按归日计入，类·天近49天 196、此前49天
        // 4，完整度 100% 与 4/196=2.0%→2%，未四舍五入
        // 相差高 98.0 个百分点。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 10, 29, 0, 0), days: 50, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase22
            .completenessRolling49(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [196, 4])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [100, 2])
        XCTAssertEqual(completeness.segments.map(\.recordedDays),
                       [49, 1])
        XCTAssertEqual(completeness.windowPoints, 200)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近49天比此前49天高 98.0 个百分点"))

        let archive = ReportDeepeningPhase22.archiveRolling49(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.sleepDays), [49, 1])
        XCTAssertEqual(archive.segments.map(\.recordedDays), [49, 1])

        // 只有近49天有记录：此前49天百分比 nil 不填零，
        // 明说不能对照、不报相差。
        let recentOnly = ReportDeepeningPhase22
            .completenessRolling49(
                .init(steps: series(
                    from: date(2026, 10, 30, 0, 0), days: 49, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.categoryDays), [49, 0])
        XCTAssertEqual(recentOnly.segments.map(\.completenessPercent),
                       [25, nil])
        XCTAssertTrue(recentOnly.segments[1].line.contains(
            "此前49天：暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前49天暂无记录，两段不能对照，不报相差"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))

        let recentOnlyArchive = ReportDeepeningPhase22
            .archiveRolling49(
                .init(steps: series(
                    from: date(2026, 10, 30, 0, 0), days: 49, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertTrue(recentOnlyArchive.segments[1].line.contains(
            "此前49天：暂无记录，把脉 0 次"))
        XCTAssertTrue(recentOnlyArchive.summaryLine.contains(
            "此前49天暂无记录，两段不能对照"))

        let empty = ReportDeepeningPhase22.completenessRolling49(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertTrue(empty.segments[0].line.contains(
            "暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断两段完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase22.archiveRolling49(
            .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.segments[1].line.contains(
            "暂不能判断该段归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 段与窗口边界

    func testSegmentAndWindowBoundaries() {
        // 步数逐条核落点：2026-09-10 23:59 窗口之前、
        // 09-11 0:00 此前49天首日、10-29 23:59 此前49天
        // 末日、10-30 0:00 近49天首日、12-17 23:59
        // 近49天末日、12-18 0:00 今天、12-18 20:00
        // 未来（晚于 now）；0 值与 NaN 剔除不计数。
        // 两段各 2 类·天，完整度各 2/196=1.0%→1%，相同。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2026, 9, 10, 23, 59), value: 8000),
            .init(date: date(2026, 9, 11, 0, 0), value: 8000),
            .init(date: date(2026, 10, 29, 23, 59), value: 8000),
            .init(date: date(2026, 10, 30, 0, 0), value: 8000),
            .init(date: date(2026, 12, 17, 23, 59), value: 8000),
            .init(date: date(2026, 12, 18, 0, 0), value: 8000),
            .init(date: date(2026, 12, 18, 20, 0), value: 8000),
            .init(date: date(2026, 12, 10, 0, 0), value: 0),
            .init(date: date(2026, 11, 10, 0, 0), value: .nan),
        ]
        let result = ReportDeepeningPhase22.completenessRolling49(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.completenessPercent), [1, 1])
        XCTAssertEqual(result.windowPoints, 4)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.summaryLine.contains("两段完整度相同"))

        let archive = ReportDeepeningPhase22.archiveRolling49(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.stepsDays), [2, 2])
        XCTAssertTrue(archive.summaryLine.contains(
            "近49天2/49 天、此前49天2/49 天至少一类有记录"))
    }
}
