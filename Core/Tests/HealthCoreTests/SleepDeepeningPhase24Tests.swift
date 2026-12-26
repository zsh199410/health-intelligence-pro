import XCTest
@testable import HealthCore

final class SleepDeepeningPhase24Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午（星期已用 Python 核）；近63天按醒来日
    /// 为 2026-10-16 至 12-17，此前63天为 2026-08-14 至 10-15。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }
    /// 主睡眠一夜：指定醒来日 07:00 醒，睡着 minutes 分钟（单段）。
    /// 无默认参数，调用处显式传全（145 教训）。
    private func night(month: Int, day: Int,
                       minutes: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 7))!
        return [SleepInterval(
            start: end.addingTimeInterval(TimeInterval(-minutes * 60)),
            end: end, stage: .core)]
    }
    /// 带间隔的一夜：睡着 asleep 分钟、首末跨度 span 分钟
    /// （中间一段未睡着间隔 <2 小时，仍归一夜），指定日 07:00 醒。
    private func gappedNight(month: Int, day: Int,
                             asleep: Int, span: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: 7))!
        let secondStart = end.addingTimeInterval(TimeInterval(-180 * 60))
        let firstEnd = end.addingTimeInterval(TimeInterval(-span * 60 + (asleep - 180) * 60))
        let firstStart = end.addingTimeInterval(TimeInterval(-span * 60))
        return [
            SleepInterval(start: firstStart, end: firstEnd, stage: .core),
            SleepInterval(start: secondStart, end: end, stage: .core),
        ]
    }

    func testDurationRolling63() {
        // 近63天 4 夜 [480,510,450,540] 中位 495、范围 450 至 540；
        // 此前63天 3 夜 [420,450,480] 中位 450、范围 420 至 480；
        // 近63天高 45 分钟，夜数不同提示。
        // 08-13 窗口之前、今天醒来、未来各 1 夜单列。
        var samples: [SleepInterval] = []
        samples += night(month: 11, day: 20, minutes: 480)
        samples += night(month: 12, day: 5, minutes: 510)
        samples += night(month: 12, day: 14, minutes: 450)
        samples += night(month: 12, day: 17, minutes: 540)
        samples += night(month: 10, day: 10, minutes: 420)
        samples += night(month: 10, day: 13, minutes: 450)
        samples += night(month: 10, day: 15, minutes: 480)
        samples += night(month: 8, day: 13, minutes: 480)
        samples += night(month: 12, day: 18, minutes: 480)
        samples += night(month: 12, day: 25, minutes: 480)
        let report = SleepDeepeningPhase24.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.rolling.segments.map(\.label),
                       ["近63天", "此前63天"])
        XCTAssertEqual(report.rolling.segments.map(\.nights), [4, 3])
        XCTAssertEqual(report.rolling.totalNights, 7)
        XCTAssertEqual(report.rolling.segments[0].medianMinutes ?? -1, 495)
        XCTAssertEqual(report.rolling.segments[0].minMinutes ?? -1, 450)
        XCTAssertEqual(report.rolling.segments[0].maxMinutes ?? -1, 540)
        XCTAssertEqual(report.rolling.segments[1].medianMinutes ?? -1, 450)
        XCTAssertEqual(report.rolling.segments[1].minMinutes ?? -1, 420)
        XCTAssertEqual(report.rolling.segments[1].maxMinutes ?? -1, 480)
        XCTAssertTrue(report.rolling.segments[0].durationLineText.contains("近63天：4 夜"))
        XCTAssertTrue(report.rolling.segments[0].durationLineText.contains("8 小时 15 分钟"))
        XCTAssertTrue(report.rolling.segments[0].durationLineText.contains(
            "范围 7 小时 30 分钟至9 小时 0 分钟"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("近 126 个完整日共 7 夜"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("今天不进窗口"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "每段 63 天（约九周），比 56 天窗稍稳、比 30 天窗记录更多但更不贴近最近"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "近63天时长中位比此前63天高约 0 小时 45 分钟"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("不判断哪段睡得更好"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("睡得久不等于睡得好"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "只由主睡眠时长与时段内睡着占比构成，不是苹果评分"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "两段夜数不同，夜数少的一段中位数易被单夜左右"))
        XCTAssertEqual(report.rolling.outsideWindowNights, 1)
        XCTAssertEqual(report.rolling.todayExcluded, 1)
        XCTAssertEqual(report.rolling.futureExcluded, 1)
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("1 夜在 126 天窗口之前"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("1 夜是今天醒来的"))
        XCTAssertTrue(report.rolling.durationSummaryLine.contains("1 夜记录时间在未来"))
    }

    func testEfficiencyRolling63() {
        // 近63天 480/540=88.9%、510/600=85.0%，中位 86.9%；
        // 此前63天 450/500=90.0%、540/600=90.0%，中位 90.0%；
        // 近63天低 3.1 个百分点（未四舍五入值相减），夜数相同无提示。
        var samples: [SleepInterval] = []
        samples += gappedNight(month: 12, day: 15, asleep: 480, span: 540)
        samples += gappedNight(month: 12, day: 16, asleep: 510, span: 600)
        samples += gappedNight(month: 10, day: 13, asleep: 450, span: 500)
        samples += gappedNight(month: 10, day: 15, asleep: 540, span: 600)
        let report = SleepDeepeningPhase24.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.rolling.segments.map(\.nights), [2, 2])
        XCTAssertEqual(report.rolling.segments[0].medianEfficiency ?? -1,
                       (480.0 / 540.0 + 510.0 / 600.0) / 2, accuracy: 0.001)
        XCTAssertEqual(report.rolling.segments[1].medianEfficiency ?? -1,
                       0.9, accuracy: 0.001)
        XCTAssertTrue(report.rolling.segments[0].efficiencyLineText.contains("效率中位约 86.9%"))
        XCTAssertTrue(report.rolling.segments[1].efficiencyLineText.contains("效率中位约 90.0%"))
        XCTAssertTrue(report.rolling.efficiencySummaryLine.contains(
            "近63天效率中位比此前63天低 3.1 个百分点"))
        XCTAssertTrue(report.rolling.efficiencySummaryLine.contains("不是卧床效率"))
        XCTAssertTrue(report.rolling.efficiencySummaryLine.contains(
            "每段 63 天（约九周），比 56 天窗稍稳、比 30 天窗记录更多但更不贴近最近，中位数仍可能被连续六七周左右"))
        XCTAssertTrue(report.rolling.efficiencySummaryLine.contains("不判断哪段睡得更好"))
        XCTAssertFalse(report.rolling.efficiencySummaryLine.contains("两段夜数不同"))
    }

    func testSegmentBoundaries() {
        // 08-14 此前63天首日、10-15 此前63天末日、10-16 近63天首日、
        // 12-17 近63天末日，各 480 分钟；08-13 窗口之前、12-18 今天。
        var samples: [SleepInterval] = []
        samples += night(month: 8, day: 14, minutes: 480)
        samples += night(month: 10, day: 15, minutes: 480)
        samples += night(month: 10, day: 16, minutes: 480)
        samples += night(month: 12, day: 17, minutes: 480)
        samples += night(month: 8, day: 13, minutes: 480)
        samples += night(month: 12, day: 18, minutes: 480)
        let report = SleepDeepeningPhase24.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.rolling.segments.map(\.nights), [2, 2])
        XCTAssertEqual(report.rolling.totalNights, 4)
        XCTAssertEqual(report.rolling.segments[0].medianMinutes ?? -1, 480)
        XCTAssertEqual(report.rolling.segments[1].medianMinutes ?? -1, 480)
        XCTAssertEqual(report.rolling.segments[0].minMinutes ?? -1, 480)
        XCTAssertEqual(report.rolling.segments[0].maxMinutes ?? -1, 480)
        XCTAssertTrue(report.rolling.durationSummaryLine.contains(
            "近63天时长中位与此前63天相同"))
        XCTAssertFalse(report.rolling.durationSummaryLine.contains("两段夜数不同"))
        XCTAssertEqual(report.rolling.outsideWindowNights, 1)
        XCTAssertEqual(report.rolling.todayExcluded, 1)
        XCTAssertEqual(report.rolling.futureExcluded, 0)
    }

    func testEmptyOnlyRecentAndOnlyToday() {
        let empty = SleepDeepeningPhase24.evaluate(
            [], endingAt: now, calendar: calendar)
        XCTAssertEqual(empty.rolling.totalNights, 0)
        XCTAssertEqual(empty.rolling.segments.map(\.nights), [0, 0])
        XCTAssertNil(empty.rolling.segments[0].medianMinutes)
        XCTAssertNil(empty.rolling.segments[0].minMinutes)
        XCTAssertNil(empty.rolling.segments[0].maxMinutes)
        XCTAssertNil(empty.rolling.segments[0].medianEfficiency)
        XCTAssertTrue(empty.rolling.durationSummaryLine.contains("时长近63天对照暂不能判断"))
        XCTAssertTrue(empty.rolling.efficiencySummaryLine.contains("效率近63天对照暂不能判断"))
        XCTAssertTrue(empty.rolling.durationSummaryLine.contains("没有记录不等于没睡好"))
        // 只有近63天：此前63天点名不能对照，不报相差。
        let recentOnly = SleepDeepeningPhase24.evaluate(
            night(month: 12, day: 15, minutes: 480), endingAt: now, calendar: calendar)
        XCTAssertEqual(recentOnly.rolling.segments.map(\.nights), [1, 0])
        XCTAssertTrue(recentOnly.rolling.segments[1].durationLineText.contains("没有记录到主睡眠"))
        XCTAssertTrue(recentOnly.rolling.durationSummaryLine.contains(
            "此前63天暂无主睡眠记录，两段不能对照"))
        XCTAssertFalse(recentOnly.rolling.durationSummaryLine.contains("比此前63天"))
        // 同醒来日两段主睡眠（07:00 醒 480 分钟、16:00 醒 240 分钟，
        // 间隔 5 小时分属两段）只取最长一夜，夜数仍 1、中位 480。
        var sameDay = night(month: 12, day: 15, minutes: 480)
        let napEnd = calendar.date(from: DateComponents(
            year: 2026, month: 12, day: 15, hour: 16))!
        sameDay.append(SleepInterval(
            start: napEnd.addingTimeInterval(TimeInterval(-240 * 60)),
            end: napEnd, stage: .core))
        let longestOnly = SleepDeepeningPhase24.evaluate(
            sameDay, endingAt: now, calendar: calendar)
        XCTAssertEqual(longestOnly.rolling.segments.map(\.nights), [1, 0])
        XCTAssertEqual(longestOnly.rolling.segments[0].medianMinutes ?? -1, 480)
        // 只有今天醒来：未算完整日，仍为空态，今天单列。
        let todayOnly = SleepDeepeningPhase24.evaluate(
            night(month: 12, day: 18, minutes: 480), endingAt: now, calendar: calendar)
        XCTAssertEqual(todayOnly.rolling.totalNights, 0)
        XCTAssertEqual(todayOnly.rolling.todayExcluded, 1)
        XCTAssertEqual(todayOnly.rolling.futureExcluded, 0)
    }
}
