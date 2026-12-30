import XCTest
@testable import HealthCore

final class SleepDeepeningPhase40Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午（星期已用 Python 核）；近175天按醒来日
    /// 为 2026-06-26 至 12-17，此前175天为 2026-01-02 至 06-25。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }
    /// 主睡眠一夜：指定醒来日 07:00 醒，睡着 minutes 分钟（单段核心）。
    /// 无默认参数，调用处显式传全（145 教训）。
    private func night(month: Int, day: Int,
                       minutes: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 7))!
        return [SleepInterval(
            start: end.addingTimeInterval(TimeInterval(-minutes * 60)),
            end: end, stage: .core)]
    }
    /// 带深睡分期的一夜：睡着 total 分钟、其中深睡 deep 分钟
    /// （核心段在前、深睡段在后连续相接），指定日 07:00 醒。
    private func stagedNight(month: Int, day: Int,
                             total: Int, deep: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 7))!
        let deepStart = end.addingTimeInterval(TimeInterval(-deep * 60))
        let start = end.addingTimeInterval(TimeInterval(-total * 60))
        return [
            SleepInterval(start: start, end: deepStart, stage: .core),
            SleepInterval(start: deepStart, end: end, stage: .deep),
        ]
    }

    func testDurationRolling175() {
        // 近175天 4 夜 [480,510,450,540] 中位 495、范围 450 至 540；
        // 此前175天 3 夜 [420,450,480] 中位 450、范围 420 至 480；
        // 近175天高 45 分钟，夜数不同提示。
        // 01-01 窗口之前、今天醒来、未来各 1 夜单列。
        var samples: [SleepInterval] = []
        samples += night(month: 11, day: 20, minutes: 480)
        samples += night(month: 12, day: 5, minutes: 510)
        samples += night(month: 12, day: 14, minutes: 450)
        samples += night(month: 12, day: 17, minutes: 540)
        samples += night(month: 6, day: 25, minutes: 420)
        samples += night(month: 6, day: 18, minutes: 450)
        samples += night(month: 6, day: 11, minutes: 480)
        samples += night(month: 1, day: 1, minutes: 480)
        samples += night(month: 12, day: 18, minutes: 480)
        samples += night(month: 12, day: 25, minutes: 480)
        let report = SleepDeepeningPhase40.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.rolling.segments.map(\.label),
                       ["近175天", "此前175天"])
        XCTAssertEqual(report.rolling.segments.map(\.nights), [4, 3])
        XCTAssertEqual(report.rolling.totalNights, 7)
        XCTAssertEqual(report.rolling.segments[0].medianMinutes ?? -1, 495)
        XCTAssertEqual(report.rolling.segments[0].minMinutes ?? -1, 450)
        XCTAssertEqual(report.rolling.segments[0].maxMinutes ?? -1, 540)
        XCTAssertEqual(report.rolling.segments[1].medianMinutes ?? -1, 450)
        XCTAssertEqual(report.rolling.segments[1].minMinutes ?? -1, 420)
        XCTAssertEqual(report.rolling.segments[1].maxMinutes ?? -1, 480)
        XCTAssertTrue(report.rolling.segments[0].durationLineText.contains("近175天：4 夜"))
        XCTAssertTrue(report.rolling.segments[0].durationLineText.contains("8 小时 15 分钟"))
        XCTAssertTrue(report.rolling.segments[0].durationLineText.contains(
            "范围 7 小时 30 分钟至9 小时 0 分钟"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("近 350 个完整日共 7 夜"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("今天不进窗口"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "每段 175 天（约二十五周），比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，中位数仍可能被连续二十二二十三周左右"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "近175天时长中位比此前175天高约 0 小时 45 分钟"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("不判断哪段睡得更好"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("睡得久不等于睡得好"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "两段夜数不同，夜数少的一段中位数易被单夜左右"))
        XCTAssertEqual(report.rolling.outsideWindowNights, 1)
        XCTAssertEqual(report.rolling.todayExcluded, 1)
        XCTAssertEqual(report.rolling.futureExcluded, 1)
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("1 夜在 350 天窗口之前"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("1 夜是今天醒来的"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("1 夜记录时间在未来"))
    }

    func testDeepShareRolling175() {
        // 近175天深睡占比 96/480=20.0%、75/500=15.0%，中位 17.5%；
        // 此前175天 90/450=20.0%、108/540=20.0%，中位 20.0%；
        // 近175天低 2.5 个百分点（未四舍五入值相减），夜数相同无提示。
        var samples: [SleepInterval] = []
        samples += stagedNight(month: 12, day: 15, total: 480, deep: 96)
        samples += stagedNight(month: 12, day: 16, total: 500, deep: 75)
        samples += stagedNight(month: 6, day: 25, total: 450, deep: 90)
        samples += stagedNight(month: 6, day: 18, total: 540, deep: 108)
        let report = SleepDeepeningPhase40.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.rolling.segments.map(\.nights), [2, 2])
        XCTAssertEqual(report.rolling.segments.map(\.deepNights), [2, 2])
        XCTAssertEqual(report.rolling.segments[0].medianDeepShare ?? -1,
                       (96.0 / 480.0 + 75.0 / 500.0) / 2, accuracy: 0.001)
        XCTAssertEqual(report.rolling.segments[1].medianDeepShare ?? -1,
                       0.2, accuracy: 0.001)
        XCTAssertTrue(report.rolling.segments[0].deepLineText.contains("深睡占比中位约 17.5%"))
        XCTAssertTrue(report.rolling.segments[1].deepLineText.contains("深睡占比中位约 20.0%"))
        XCTAssertTrue(report.rolling.deepSummaryLine.contains(
            "近175天深睡占比中位比此前175天低 2.5 个百分点"))
        XCTAssertTrue(report.rolling.deepSummaryLine.contains("只统计有分期记录的夜"))
        XCTAssertTrue(report.rolling.deepSummaryLine.contains(
            "每段 175 天（约二十五周），比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，中位数仍可能被连续二十二二十三周左右"))
        XCTAssertTrue(report.rolling.deepSummaryLine.contains("不判断哪段睡得更好"))
        XCTAssertFalse(report.rolling.deepSummaryLine.contains("两段夜数不同"))
    }

    func testSegmentBoundaries() {
        // 01-02 此前175天首日、06-25 此前175天末日、06-26 近175天首日、
        // 12-17 近175天末日，各 480 分钟；01-01 窗口之前、12-18 今天。
        var samples: [SleepInterval] = []
        samples += night(month: 1, day: 2, minutes: 480)
        samples += night(month: 6, day: 25, minutes: 480)
        samples += night(month: 6, day: 26, minutes: 480)
        samples += night(month: 12, day: 17, minutes: 480)
        samples += night(month: 1, day: 1, minutes: 480)
        samples += night(month: 12, day: 18, minutes: 480)
        let report = SleepDeepeningPhase40.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.rolling.segments.map(\.nights), [2, 2])
        XCTAssertEqual(report.rolling.totalNights, 4)
        XCTAssertEqual(report.rolling.segments[0].medianMinutes ?? -1, 480)
        XCTAssertEqual(report.rolling.segments[1].medianMinutes ?? -1, 480)
        XCTAssertEqual(report.rolling.segments[0].minMinutes ?? -1, 480)
        XCTAssertEqual(report.rolling.segments[0].maxMinutes ?? -1, 480)
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "近175天时长中位与此前175天相同"))
        XCTAssertFalse(report.rolling.durationSummaryLine.contains("两段夜数不同"))
        XCTAssertEqual(report.rolling.outsideWindowNights, 1)
        XCTAssertEqual(report.rolling.todayExcluded, 1)
        XCTAssertEqual(report.rolling.futureExcluded, 0)
    }

    func testEmptyOnlyRecentAndOnlyToday() {
        let empty = SleepDeepeningPhase40.evaluate(
            [], endingAt: now, calendar: calendar)
        XCTAssertEqual(empty.rolling.totalNights, 0)
        XCTAssertEqual(empty.rolling.segments.map(\.nights), [0, 0])
        XCTAssertEqual(empty.rolling.segments.map(\.deepNights), [0, 0])
        XCTAssertNil(empty.rolling.segments[0].medianMinutes)
        XCTAssertNil(empty.rolling.segments[0].minMinutes)
        XCTAssertNil(empty.rolling.segments[0].maxMinutes)
        XCTAssertNil(empty.rolling.segments[0].medianDeepShare)
        XCTAssertTrue(empty.rolling.durationSummaryLine.contains("时长近175天对照暂不能判断"))
        XCTAssertTrue(empty.rolling.deepSummaryLine.contains("深睡占比近175天对照暂不能判断"))
        XCTAssertTrue(empty.rolling.durationSummaryLine.contains("没有记录不等于没睡好"))
        // 只有近175天：此前175天点名不能对照，不报相差。
        let recentOnly = SleepDeepeningPhase40.evaluate(
            night(month: 12, day: 15, minutes: 480), endingAt: now, calendar: calendar)
        XCTAssertEqual(recentOnly.rolling.segments.map(\.nights), [1, 0])
        XCTAssertTrue(recentOnly.rolling.segments[1].durationLineText.contains("没有记录到主睡眠"))
        XCTAssertTrue(recentOnly.rolling.durationSummaryLine.contains(
            "此前175天暂无主睡眠记录，两段不能对照"))
        XCTAssertFalse(recentOnly.rolling.durationSummaryLine.contains("比此前175天"))
        // 两段都有主睡眠但只有近175天有分期：深睡占比不能对照、不填零。
        var deepPartial = stagedNight(month: 12, day: 15, total: 480, deep: 96)
        let unspecifiedEnd = calendar.date(from: DateComponents(
            year: 2026, month: 6, day: 25, hour: 7))!
        deepPartial.append(SleepInterval(
            start: unspecifiedEnd.addingTimeInterval(TimeInterval(-480 * 60)),
            end: unspecifiedEnd, stage: .unspecified))
        let deepReport = SleepDeepeningPhase40.evaluate(
            deepPartial, endingAt: now, calendar: calendar)
        XCTAssertEqual(deepReport.rolling.segments.map(\.nights), [1, 1])
        XCTAssertEqual(deepReport.rolling.segments.map(\.deepNights), [1, 0])
        XCTAssertNil(deepReport.rolling.segments[1].medianDeepShare)
        XCTAssertTrue(deepReport.rolling.segments[1].deepLineText.contains(
            "暂无深睡分期记录"))
        XCTAssertTrue(deepReport.rolling.deepSummaryLine.contains(
            "此前175天暂无深睡分期记录，两段不能对照"))
        XCTAssertTrue(deepReport.rolling.deepSummaryLine.contains(
            "没有分期记录不等于没有深睡"))
        XCTAssertFalse(deepReport.rolling.deepSummaryLine.contains("比此前175天"))
        // 同醒来日两段主睡眠（07:00 醒 480 分钟、16:00 醒 240 分钟，
        // 间隔 5 小时分属两段）只取最长一夜，夜数仍 1、中位 480。
        var sameDay = night(month: 12, day: 15, minutes: 480)
        let napEnd = calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 15, hour: 16))!
        sameDay.append(SleepInterval(
            start: napEnd.addingTimeInterval(TimeInterval(-240 * 60)),
            end: napEnd, stage: .core))
        let longestOnly = SleepDeepeningPhase40.evaluate(
            sameDay, endingAt: now, calendar: calendar)
        XCTAssertEqual(longestOnly.rolling.segments.map(\.nights), [1, 0])
        XCTAssertEqual(longestOnly.rolling.segments[0].medianMinutes ?? -1, 480)
        // 只有今天醒来：未算完整日，仍为空态，今天单列。
        let todayOnly = SleepDeepeningPhase40.evaluate(
            night(month: 12, day: 18, minutes: 480), endingAt: now, calendar: calendar)
        XCTAssertEqual(todayOnly.rolling.totalNights, 0)
        XCTAssertEqual(todayOnly.rolling.todayExcluded, 1)
        XCTAssertEqual(todayOnly.rolling.futureExcluded, 0)
    }
}
