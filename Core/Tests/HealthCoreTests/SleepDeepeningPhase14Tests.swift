import XCTest
@testable import HealthCore

final class SleepDeepeningPhase14Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }
    /// 固定周五 2026-12-18 中午（星期已用 date 核）；近 800 个完整日
    /// 按醒来日为 2024-10-09（周三）至 2026-12-17（周四）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }
    /// 主睡眠一夜：指定醒来日 07:00 醒，睡着 minutes 分钟（单段）。
    private func night(year: Int = 2026, month: Int, day: Int,
                       minutes: Int = 480) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 7))!
        return [SleepInterval(
            start: end.addingTimeInterval(TimeInterval(-minutes * 60)),
            end: end, stage: .core)]
    }
    /// 带间隔的一夜：睡着 asleep 分钟、首末跨度 span 分钟
    /// （中间一段未睡着间隔 <2 小时，仍归一夜），指定月 15 日 07:00 醒。
    private func gappedNight(month: Int, asleep: Int, span: Int) -> [SleepInterval] {
        let end = calendar.date(from: DateComponents(
            year: 2026, month: month, day: 15, hour: 7))!
        let secondStart = end.addingTimeInterval(TimeInterval(-180 * 60))
        let firstEnd = end.addingTimeInterval(TimeInterval(-span * 60 + (asleep - 180) * 60))
        let firstStart = end.addingTimeInterval(TimeInterval(-span * 60))
        return [
            SleepInterval(start: firstStart, end: firstEnd, stage: .core),
            SleepInterval(start: secondStart, end: end, stage: .core),
        ]
    }

    func testDurationMonthDistribution() {
        // 2026 年一月至十二月各 1 夜（均 15 日醒来，十二月 15 日
        // 早于今天为完整日）：时长 [480,420,540,450,510,600,570,
        // 460,530,490,520,550]，各占 8.3%，最高六月、最低二月，
        // 相差 180 分钟。2024-10-08 窗口外、今天醒来不进完整日、
        // 未来排除。
        let minutes = [480, 420, 540, 450, 510, 600,
                       570, 460, 530, 490, 520, 550]
        var samples: [SleepInterval] = []
        for (index, value) in minutes.enumerated() {
            samples += night(month: index + 1, day: 15, minutes: value)
        }
        samples += night(year: 2024, month: 10, day: 8)
        samples += night(month: 12, day: 18)
        samples += night(month: 12, day: 25)
        let report = SleepDeepeningPhase14.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.calendar.groups.map(\.nights),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(report.calendar.groups.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(report.calendar.groups.map(\.label),
                       ["一月", "二月", "三月", "四月", "五月", "六月",
                        "七月", "八月", "九月", "十月", "十一月", "十二月"])
        XCTAssertEqual(report.calendar.totalNights, 12)
        XCTAssertEqual(report.calendar.groups[0].share ?? -1, 1.0 / 12.0,
                       accuracy: 0.001)
        XCTAssertEqual(report.calendar.groups.map { $0.medianMinutes ?? -1 },
                       minutes.map { Double($0) })
        XCTAssertTrue(report.calendar.groups[0].durationLineText.contains("占 8.3%"))
        XCTAssertTrue(report.calendar.groups[0].durationLineText.contains("1 天有记录"))
        XCTAssertTrue(report.calendar.groups[0].durationLineText.contains("8 小时 0 分钟"))
        XCTAssertTrue(report.calendar.groups[5].durationLineText.contains("六月：1 夜"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("近 800 个完整日共 12 夜"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("不同年份的同月合并"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("夜数和占比不直接比多少"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains(
            "时长中位最高的是六月、最低的是二月"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("相差约 3 小时 0 分钟"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("不判断哪个月睡得更好"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains(
            "记录少的月份中位数易被单夜左右"))
        XCTAssertEqual(report.calendar.outsideWindowNights, 1)
        XCTAssertEqual(report.calendar.futureExcluded, 1)
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("1 夜在 800 天窗口外"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains("1 夜记录时间在未来"))
    }

    func testEfficiencyMonth() {
        // 一月 480/540=88.9%、二月 420/480=87.5%、三月 540/600=90.0%、
        // 四月 450/500=90.0%、五月 510/600=85.0%、六月 600/630=95.2%、
        // 七月 570/600=95.0%；最高六月、最低五月，
        // 相差 10.2 个百分点（未四舍五入值相减）；八月至十二月缺组点名。
        var samples: [SleepInterval] = []
        samples += gappedNight(month: 1, asleep: 480, span: 540)
        samples += gappedNight(month: 2, asleep: 420, span: 480)
        samples += gappedNight(month: 3, asleep: 540, span: 600)
        samples += gappedNight(month: 4, asleep: 450, span: 500)
        samples += gappedNight(month: 5, asleep: 510, span: 600)
        samples += gappedNight(month: 6, asleep: 600, span: 630)
        samples += gappedNight(month: 7, asleep: 570, span: 600)
        let report = SleepDeepeningPhase14.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.calendar.groups.map(\.nights),
                       [1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0])
        XCTAssertEqual(report.calendar.groups[0].medianEfficiency ?? -1,
                       480.0 / 540.0, accuracy: 0.001)
        XCTAssertEqual(report.calendar.groups[5].medianEfficiency ?? -1,
                       600.0 / 630.0, accuracy: 0.001)
        XCTAssertTrue(report.calendar.groups[0].efficiencyLineText.contains("效率中位约 88.9%"))
        XCTAssertTrue(report.calendar.groups[5].efficiencyLineText.contains("效率中位约 95.2%"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains(
            "效率中位最高的是六月、最低的是五月"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains("相差 10.2 个百分点"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains("不是卧床效率"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains("不判断哪个月睡得更好"))
        XCTAssertTrue(report.calendar.efficiencySummaryLine.contains(
            "八月、九月、十月、十一月、十二月暂无记录"))
    }

    func testMonthBoundariesAndCrossYearMerge() {
        // 2026-01-01 醒来归一月组（12 月 31 日夜睡过去也算一月）；
        // 2026-03-01 醒来归三月组；2025-12-31 与 2026-12-17 醒来
        // 跨年合并十二月组 2 夜，中位 (480+600)/2=540；
        // 窗口首日 2024-10-09 醒来计入十月组，2024-10-08 在窗口外。
        var samples: [SleepInterval] = []
        samples += night(month: 1, day: 1)
        samples += night(month: 3, day: 1)
        samples += night(year: 2025, month: 12, day: 31, minutes: 480)
        samples += night(month: 12, day: 17, minutes: 600)
        samples += night(year: 2024, month: 10, day: 9)
        samples += night(year: 2024, month: 10, day: 8)
        let report = SleepDeepeningPhase14.evaluate(
            samples, endingAt: now, calendar: calendar)
        XCTAssertEqual(report.calendar.groups.map(\.nights),
                       [1, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 2])
        XCTAssertEqual(report.calendar.totalNights, 5)
        XCTAssertEqual(report.calendar.groups[11].medianMinutes ?? -1, 540)
        XCTAssertEqual(report.calendar.groups[11].share ?? -1, 2.0 / 5.0,
                       accuracy: 0.001)
        XCTAssertTrue(report.calendar.groups[11].durationLineText.contains("占 40.0%"))
        XCTAssertEqual(report.calendar.outsideWindowNights, 1)
        XCTAssertTrue(report.calendar.durationSummaryLine.contains(
            "二月、四月、五月、六月、七月、八月、九月、十一月暂无记录"))
        XCTAssertTrue(report.calendar.durationSummaryLine.contains(
            "不代表那个月作息正常或异常"))
    }

    func testEmptyOnlyJanuaryAndOnlyToday() {
        let empty = SleepDeepeningPhase14.evaluate(
            [], endingAt: now, calendar: calendar)
        XCTAssertEqual(empty.calendar.totalNights, 0)
        XCTAssertEqual(empty.calendar.groups.map(\.nights),
                       [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertNil(empty.calendar.groups[0].share)
        XCTAssertNil(empty.calendar.groups[0].medianMinutes)
        XCTAssertNil(empty.calendar.groups[0].medianEfficiency)
        XCTAssertTrue(empty.calendar.durationSummaryLine.contains("时长月份暂不能判断"))
        XCTAssertTrue(empty.calendar.efficiencySummaryLine.contains("效率月份暂不能判断"))
        XCTAssertTrue(empty.calendar.durationSummaryLine.contains("没有记录不等于没睡好"))
        // 只有一月醒来：二月至十二月缺组点名，不报最高最低相差。
        let januaryOnly = SleepDeepeningPhase14.evaluate(
            night(month: 1, day: 15), endingAt: now, calendar: calendar)
        XCTAssertEqual(januaryOnly.calendar.groups.map(\.nights),
                       [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(januaryOnly.calendar.groups[1].durationLineText.contains("没有记录到主睡眠"))
        XCTAssertTrue(januaryOnly.calendar.durationSummaryLine.contains(
            "二月、三月、四月、五月、六月、七月、八月、九月、十月、十一月、十二月暂无记录"))
        XCTAssertFalse(januaryOnly.calendar.durationSummaryLine.contains("相差约"))
        // 只有今天醒来：未算完整日，仍为空态。
        let todayOnly = SleepDeepeningPhase14.evaluate(
            night(month: 12, day: 18), endingAt: now, calendar: calendar)
        XCTAssertEqual(todayOnly.calendar.totalNights, 0)
        XCTAssertEqual(todayOnly.calendar.futureExcluded, 0)
    }
}
