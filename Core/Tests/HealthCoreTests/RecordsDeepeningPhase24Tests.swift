import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase24Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day,
                                           hour: hour))!
    }

    private func entry(_ year: Int, _ month: Int, _ day: Int, _ hour: Int,
                       _ category: JournalEntry.Category) -> JournalEntry {
        JournalEntry(timestamp: date(year, month, day, hour), category: category,
                     title: "记录", detail: "")
    }

    // now = 2026-12-18 周五 12 时，近63天为 2026 年 10 月 16 日
    // 至 12 月 17 日，此前63天为 8 月 14 日至 10 月 15 日，
    // 今天不进窗口。

    func testSymptomRolling63() {
        // 近63天逐条核：10/16 0 时（真实时刻零点按归日进近段）、
        // 12/8 同日两条算一天、12/17 23 时，共 4 条 3 天，
        // 有记占比 3/63 约 5%；此前63天：8/14 0 时、10/15 23 时，
        // 共 2 条 2 天，有记占比 2/63 约 3%。相差用未四舍五入
        // 值 (3-2)/63 约 1.6 个百分点。用药不进症状，
        // 窗口外/今天/未来各 1 条。
        let entries = [
            entry(2026, 10, 16, 0, .symptom),
            entry(2026, 12, 8, 8, .symptom),
            entry(2026, 12, 8, 9, .symptom),
            entry(2026, 12, 17, 23, .symptom),
            entry(2026, 8, 14, 0, .symptom),
            entry(2026, 10, 15, 23, .symptom),
            entry(2026, 12, 15, 8, .medication),
            entry(2026, 8, 13, 23, .symptom),
            entry(2026, 12, 18, 8, .symptom),
            entry(2026, 12, 18, 20, .symptom)
        ]
        let result = RecordsDeepeningPhase24.symptomRolling63(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [4, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 2])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [5, 3])
        XCTAssertEqual(result.totalCount, 6)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近63天：4 条（3 天） · 有记 3/63 天（5%）"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前63天：2 条（2 天） · 有记 2/63 天（3%）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近63天与此前63天共 6 条症状记录"))
        XCTAssertTrue(result.summaryLine.contains("今天不进窗口"))
        XCTAssertTrue(result.summaryLine.contains("滚动窗口"))
        XCTAssertTrue(result.summaryLine.contains("二十三期近56天对照不同"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比近63天比此前63天高 1.6 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("只描述记录分布"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比仍可能被连续六七周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains("不一定是症状开始的时刻"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("某段没记不代表那段没有症状"))
        XCTAssertTrue(result.summaryLine.contains("症状持续或加重请及时就医"))
        XCTAssertTrue(result.summaryLine.contains(
            "另有 1 条在近 126 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains("有 1 条记录时间在未来"))
    }

    func testSymptomRollingMissingSegmentAndEmpty() {
        // 只有近63天：此前段无记录占比 nil 不填零，明说不能
        // 对照、不报百分点相差。
        let onlyRecent = RecordsDeepeningPhase24.symptomRolling63(
            entries: [entry(2026, 10, 16, 0, .symptom),
                      entry(2026, 12, 17, 23, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyRecent.segments.map(\.count), [2, 0])
        XCTAssertEqual(onlyRecent.segments.map(\.recordedSharePercent),
                       [3, nil])
        XCTAssertTrue(onlyRecent.segments[1].lineText.contains(
            "此前63天：没有记录"))
        XCTAssertTrue(onlyRecent.summaryLine.contains(
            "此前63天没有记录，两段不能对照，不报相差"))
        XCTAssertFalse(onlyRecent.summaryLine.contains("个百分点"))

        // 只有此前63天：近段点名不能对照。
        let onlyPrior = RecordsDeepeningPhase24.symptomRolling63(
            entries: [entry(2026, 8, 14, 0, .symptom),
                      entry(2026, 10, 15, 23, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyPrior.segments.map(\.recordedSharePercent),
                       [nil, 3])
        XCTAssertTrue(onlyPrior.summaryLine.contains(
            "近63天没有记录，两段不能对照，不报相差"))

        // 空态两段占比 nil，不填零。
        let empty = RecordsDeepeningPhase24.symptomRolling63(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.recordedSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("症状近63天对照无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalRolling63() {
        // 全部类别逐条核：近63天笔记与用药同日两条算一天、
        // 另症状一条，共 3 条 2 天，有记占比 2/63 约 3%；
        // 此前63天四条四天，有记占比 4/63 约 6%。相差用
        // 未四舍五入值 (2-4)/63 约低 3.2 个百分点。
        // 窗口外/今天/未来各 1 条。
        let entries = [
            entry(2026, 12, 12, 8, .note),
            entry(2026, 12, 12, 9, .medication),
            entry(2026, 12, 16, 10, .symptom),
            entry(2026, 8, 14, 8, .note),
            entry(2026, 10, 13, 8, .symptom),
            entry(2026, 10, 14, 8, .medication),
            entry(2026, 10, 15, 8, .note),
            entry(2026, 8, 13, 8, .note),
            entry(2026, 12, 18, 8, .note),
            entry(2026, 12, 25, 12, .note)
        ]
        let result = RecordsDeepeningPhase24.journalRolling63(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [3, 4])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 4])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [3, 6])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近63天与此前63天共 7 条日志"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比近63天比此前63天低 3.2 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("对照只看记录习惯"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比仍可能被连续六七周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalRollingBoundariesAndEmpty() {
        // 段边界逐条核：8/13 23 时窗口外、8/14 0 时此前段
        // 首日、10/15 23 时此前段末日、10/16 0 时近段首日、
        // 12/17 23 时近段末日、12/18 0 时今天。两段各 2 条
        // 2 天，有记占比相同，相差 0.0 个百分点。
        let result = RecordsDeepeningPhase24.journalRolling63(
            entries: [entry(2026, 8, 13, 23, .note),
                      entry(2026, 8, 14, 0, .note),
                      entry(2026, 10, 15, 23, .medication),
                      entry(2026, 10, 16, 0, .symptom),
                      entry(2026, 12, 17, 23, .note),
                      entry(2026, 12, 18, 0, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [3, 3])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.summaryLine.contains(
            "两段有记占比相同，相差 0.0 个百分点"))

        let empty = RecordsDeepeningPhase24.journalRolling63(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.recordedSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("日志近63天对照无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("久没记录不代表相关问题消失"))

        // 只有今天：窗口内为零，今天单列明示。
        let onlyToday = RecordsDeepeningPhase24.journalRolling63(
            entries: [entry(2026, 12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyToday.totalCount, 0)
        XCTAssertEqual(onlyToday.todayExcluded, 1)
        XCTAssertTrue(onlyToday.summaryLine.contains(
            "今天的 1 条还没过完完整日"))
    }
}
