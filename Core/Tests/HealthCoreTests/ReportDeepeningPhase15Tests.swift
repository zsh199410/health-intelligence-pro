import XCTest
@testable import HealthCore

final class ReportDeepeningPhase15Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核；近30天为
    /// 2026-11-18 至 2026-12-17，此前30天为
    /// 2026-10-19 至 2026-11-17，今天不进任一段）。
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

    /// 睡眠/步数各 60 天零点日汇总锚点（2026-10-19 起，
    /// 两段各 30 天、按归日计入）、静息心率/HRV 各近30天
    /// 30 天（2026-11-18 起）；步数另加窗口之前/今天/
    /// 未来各 1 个。
    private func sampleInputs() -> WeeklyHealthSummary.Inputs {
        var steps = series(from: date(2026, 10, 19, 0, 0), days: 60, value: 8000)
        steps.append(.init(date: date(2026, 10, 18, 0, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 18, 8, 0), value: 8000))
        steps.append(.init(date: date(2026, 12, 19, 0, 0), value: 8000))
        return .init(
            sleepHours: series(from: date(2026, 10, 19, 0, 0), days: 60, value: 7.5),
            steps: steps,
            restingHeartRate: series(from: date(2026, 11, 18, 0, 0), days: 30, value: 60),
            hrvSDNN: series(from: date(2026, 11, 18, 0, 0), days: 30, value: 45))
    }

    // MARK: 完整度近30天对照

    func testCompletenessRecentComparison() {
        // 近30天四类齐全类·天 120/120 完整度 100%；
        // 此前30天只有睡眠/步数两类类·天 60/120
        // 完整度 50%；未四舍五入相差高 50.0 个百分点。
        // 逐条核：窗口点 60×2+30×2=180，窗口之前/
        // 今天/未来各 1。
        let result = ReportDeepeningPhase15.completenessRecentComparison(
            sampleInputs(), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.label),
                       ["近30天", "此前30天"])
        XCTAssertEqual(result.segments.map(\.daysInSegment), [30, 30])
        XCTAssertEqual(result.segments.map(\.categoryDays), [120, 60])
        XCTAssertEqual(result.segments.map(\.possibleCategoryDays),
                       [120, 120])
        XCTAssertEqual(result.segments.map(\.completenessPercent),
                       [100, 50])
        XCTAssertEqual(result.segments.map(\.recordedDays), [30, 30])
        XCTAssertEqual(result.windowPoints, 180)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近30天：完整度 100%（记录 120/120 类·天，30/30 天至少一类有记录）"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前30天：完整度 50%（记录 60/120 类·天，30/30 天至少一类有记录）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近30天比此前30天高 50.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains(
            "完整度低只说明记录少、不等于身体差"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.note.contains("不按自然月切分"))
        XCTAssertTrue(result.note.contains("日汇总点按归日日期计入所在段"))
        XCTAssertTrue(result.note.contains("睡眠只读近 186 天"))
        XCTAssertTrue(result.note.contains("近 60 个完整日都在读取窗内"))
    }

    // MARK: 归档近30天对照

    func testArchiveRecentComparison() {
        // 同样本加把脉：近30天 2 次、此前30天 1 次，
        // 窗口之前/今天/未来各 1 次单列。
        var inputs = sampleInputs()
        inputs = .init(
            sleepHours: inputs.sleepHours, steps: inputs.steps,
            restingHeartRate: inputs.restingHeartRate,
            hrvSDNN: inputs.hrvSDNN,
            pulseSessions: [
                .init(date: date(2026, 11, 20, 8, 0)),
                .init(date: date(2026, 12, 17, 23, 0)),
                .init(date: date(2026, 10, 19, 0, 0)),
                .init(date: date(2026, 10, 18, 20, 0)),
                .init(date: date(2026, 12, 18, 8, 0)),
                .init(date: date(2026, 12, 19, 8, 0)),
            ])
        let result = ReportDeepeningPhase15.archiveRecentComparison(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.segments.map(\.sleepDays), [30, 30])
        XCTAssertEqual(result.segments.map(\.stepsDays), [30, 30])
        XCTAssertEqual(result.segments.map(\.restingDays), [30, 0])
        XCTAssertEqual(result.segments.map(\.hrvDays), [30, 0])
        XCTAssertEqual(result.segments.map(\.recordedDays), [30, 30])
        XCTAssertEqual(result.segments.map(\.pulseCount), [2, 1])
        XCTAssertEqual(result.windowPoints, 180)
        XCTAssertEqual(result.pulseBeforeWindow, 1)
        XCTAssertEqual(result.pulseToday, 1)
        XCTAssertEqual(result.pulseFuture, 1)
        XCTAssertTrue(result.segments[0].line.contains(
            "近30天：睡眠 30 天、步数 30 天、静息心率 30 天、HRV 30 天、把脉 2 次"))
        XCTAssertTrue(result.segments[1].line.contains(
            "此前30天：睡眠 30 天、步数 30 天、静息心率 0 天、HRV 0 天、把脉 1 次"))
        XCTAssertTrue(result.segments[0].line.contains(
            "只核对分布，不判可归档"))
        XCTAssertTrue(result.summaryLine.contains(
            "近30天30/30 天、此前30天30/30 天至少一类有记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "把脉近30天 2 次、此前30天 1 次"))
        XCTAssertTrue(result.summaryLine.contains("不判可归档"))
        XCTAssertTrue(result.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(result.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(result.note.contains("把脉按真实测量日期分段"))
    }

    // MARK: 锚点按归日计入、单段无记录与空态

    func testAnchoredCountedByDaySingleSegmentAndEmpty() {
        // 真实页面形状：四类各 31 个零点日汇总锚点
        // （2026-11-17 起，此前30天 1 天、近30天 30 天）
        // ——本期按归日计入，类·天近30天 120、此前30天
        // 4，完整度 100% 与 4/120=3.3%→3%，未四舍五入
        // 相差高 96.7 个百分点。
        func anchored(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 11, 17, 0, 0), days: 31, value: value)
        }
        let inputs = WeeklyHealthSummary.Inputs(
            sleepHours: anchored(7.5), steps: anchored(8000),
            restingHeartRate: anchored(60), hrvSDNN: anchored(45))
        let completeness = ReportDeepeningPhase15
            .completenessRecentComparison(
                inputs, now: now, calendar: calendar)
        XCTAssertEqual(completeness.segments.map(\.categoryDays),
                       [120, 4])
        XCTAssertEqual(completeness.segments.map(\.completenessPercent),
                       [100, 3])
        XCTAssertEqual(completeness.segments.map(\.recordedDays),
                       [30, 1])
        XCTAssertEqual(completeness.windowPoints, 124)
        XCTAssertTrue(completeness.summaryLine.contains(
            "近30天比此前30天高 96.7 个百分点"))

        let archive = ReportDeepeningPhase15.archiveRecentComparison(
            inputs, now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.sleepDays), [30, 1])
        XCTAssertEqual(archive.segments.map(\.recordedDays), [30, 1])

        // 只有近30天有记录：此前30天百分比 nil 不填零，
        // 明说不能对照、不报相差。
        let recentOnly = ReportDeepeningPhase15
            .completenessRecentComparison(
                .init(steps: series(
                    from: date(2026, 11, 18, 0, 0), days: 30, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertEqual(recentOnly.segments.map(\.categoryDays), [30, 0])
        XCTAssertEqual(recentOnly.segments.map(\.completenessPercent),
                       [25, nil])
        XCTAssertTrue(recentOnly.segments[1].line.contains(
            "此前30天：暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(recentOnly.summaryLine.contains(
            "此前30天暂无记录，两段不能对照，不报相差"))
        XCTAssertFalse(recentOnly.summaryLine.contains("个百分点"))

        let recentOnlyArchive = ReportDeepeningPhase15
            .archiveRecentComparison(
                .init(steps: series(
                    from: date(2026, 11, 18, 0, 0), days: 30, value: 8000)),
                now: now, calendar: calendar)
        XCTAssertTrue(recentOnlyArchive.segments[1].line.contains(
            "此前30天：暂无记录，把脉 0 次"))
        XCTAssertTrue(recentOnlyArchive.summaryLine.contains(
            "此前30天暂无记录，两段不能对照"))

        let empty = ReportDeepeningPhase15.completenessRecentComparison(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.segments.map(\.completenessPercent),
                       [nil, nil])
        XCTAssertTrue(empty.segments[0].line.contains(
            "暂无记录，暂不能判断该段完整度"))
        XCTAssertTrue(empty.summaryLine.contains(
            "暂不能判断两段完整度"))
        XCTAssertTrue(empty.summaryLine.contains("不是健康分数"))

        let emptyArchive = ReportDeepeningPhase15.archiveRecentComparison(
            .init(), now: now, calendar: calendar)
        XCTAssertTrue(emptyArchive.segments[1].line.contains(
            "暂不能判断该段归档构成"))
        XCTAssertTrue(emptyArchive.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 段与窗口边界

    func testSegmentAndWindowBoundaries() {
        // 步数逐条核落点：2026-10-18 23:59 窗口之前、
        // 10-19 0:00 此前30天首日、11-17 23:59 此前30天
        // 末日、11-18 0:00 近30天首日、12-17 23:59
        // 近30天末日、12-18 0:00 今天、12-18 20:00
        // 未来（晚于 now）；0 值与 NaN 剔除不计数。
        // 两段各 2 类·天，完整度各 2/120=1.7%→2%，相同。
        let steps: [WeeklyHealthSummary.DayValue] = [
            .init(date: date(2026, 10, 18, 23, 59), value: 8000),
            .init(date: date(2026, 10, 19, 0, 0), value: 8000),
            .init(date: date(2026, 11, 17, 23, 59), value: 8000),
            .init(date: date(2026, 11, 18, 0, 0), value: 8000),
            .init(date: date(2026, 12, 17, 23, 59), value: 8000),
            .init(date: date(2026, 12, 18, 0, 0), value: 8000),
            .init(date: date(2026, 12, 18, 20, 0), value: 8000),
            .init(date: date(2026, 12, 1, 0, 0), value: 0),
            .init(date: date(2026, 11, 1, 0, 0), value: .nan),
        ]
        let result = ReportDeepeningPhase15.completenessRecentComparison(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(result.segments.map(\.categoryDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.completenessPercent), [2, 2])
        XCTAssertEqual(result.windowPoints, 4)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.summaryLine.contains("两段完整度相同"))

        let archive = ReportDeepeningPhase15.archiveRecentComparison(
            .init(steps: steps), now: now, calendar: calendar)
        XCTAssertEqual(archive.segments.map(\.stepsDays), [2, 2])
        XCTAssertTrue(archive.summaryLine.contains(
            "近30天2/30 天、此前30天2/30 天至少一类有记录"))
    }
}
