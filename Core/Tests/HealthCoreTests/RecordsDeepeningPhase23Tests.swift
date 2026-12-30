import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase23Tests: XCTestCase {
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

    // now = 2026-12-18 周五 12 时，近56天为 2026 年 10 月 23 日
    // 至 12 月 17 日，此前56天为 8 月 28 日至 10 月 22 日，
    // 今天不进窗口。

    func testSymptomRolling56() {
        // 近56天逐条核：10/23 0 时（真实时刻零点按归日进近段）、
        // 12/8 同日两条算一天、12/17 23 时，共 4 条 3 天，
        // 有记占比 3/56 约 5%；此前56天：8/28 0 时、10/22 23 时，
        // 共 2 条 2 天，有记占比 2/56 约 4%。相差用未四舍五入
        // 值 (3-2)/56 约 1.8 个百分点。用药不进症状，
        // 窗口外/今天/未来各 1 条。
        let entries = [
            entry(2026, 10, 23, 0, .symptom),
            entry(2026, 12, 8, 8, .symptom),
            entry(2026, 12, 8, 9, .symptom),
            entry(2026, 12, 17, 23, .symptom),
            entry(2026, 8, 28, 0, .symptom),
            entry(2026, 10, 22, 23, .symptom),
            entry(2026, 12, 15, 8, .medication),
            entry(2026, 8, 27, 23, .symptom),
            entry(2026, 12, 18, 8, .symptom),
            entry(2026, 12, 18, 20, .symptom)
        ]
        let result = RecordsDeepeningPhase23.symptomRolling56(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [4, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 2])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [5, 4])
        XCTAssertEqual(result.totalCount, 6)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近56天：4 条（3 天） · 有记 3/56 天（5%）"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前56天：2 条（2 天） · 有记 2/56 天（4%）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近56天与此前56天共 6 条症状记录"))
        XCTAssertTrue(result.summaryLine.contains("今天不进窗口"))
        XCTAssertTrue(result.summaryLine.contains("滚动窗口"))
        XCTAssertTrue(result.summaryLine.contains("二十二期近49天对照不同"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比近56天比此前56天高 1.8 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("只描述记录分布"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比仍可能被连续五六周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains("不一定是症状开始的时刻"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("某段没记不代表那段没有症状"))
        XCTAssertTrue(result.summaryLine.contains("症状持续或加重请及时就医"))
        XCTAssertTrue(result.summaryLine.contains(
            "另有 1 条在近 112 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains("有 1 条记录时间在未来"))
    }

    func testSymptomRollingMissingSegmentAndEmpty() {
        // 只有近56天：此前段无记录占比 nil 不填零，明说不能
        // 对照、不报百分点相差。
        let onlyRecent = RecordsDeepeningPhase23.symptomRolling56(
            entries: [entry(2026, 10, 23, 0, .symptom),
                      entry(2026, 12, 17, 23, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyRecent.segments.map(\.count), [2, 0])
        XCTAssertEqual(onlyRecent.segments.map(\.recordedSharePercent),
                       [4, nil])
        XCTAssertTrue(onlyRecent.segments[1].lineText.contains(
            "此前56天：没有记录"))
        XCTAssertTrue(onlyRecent.summaryLine.contains(
            "此前56天没有记录，两段不能对照，不报相差"))
        XCTAssertFalse(onlyRecent.summaryLine.contains("个百分点"))

        // 只有此前56天：近段点名不能对照。
        let onlyPrior = RecordsDeepeningPhase23.symptomRolling56(
            entries: [entry(2026, 8, 28, 0, .symptom),
                      entry(2026, 10, 22, 23, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyPrior.segments.map(\.recordedSharePercent),
                       [nil, 4])
        XCTAssertTrue(onlyPrior.summaryLine.contains(
            "近56天没有记录，两段不能对照，不报相差"))

        // 空态两段占比 nil，不填零。
        let empty = RecordsDeepeningPhase23.symptomRolling56(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.recordedSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("症状近56天对照无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalRolling56() {
        // 全部类别逐条核：近56天笔记与用药同日两条算一天、
        // 另症状一条，共 3 条 2 天，有记占比 2/56 约 4%；
        // 此前56天四条四天，有记占比 4/56 约 7%。相差用
        // 未四舍五入值 (2-4)/56 约低 3.6 个百分点。
        // 窗口外/今天/未来各 1 条。
        let entries = [
            entry(2026, 12, 12, 8, .note),
            entry(2026, 12, 12, 9, .medication),
            entry(2026, 12, 16, 10, .symptom),
            entry(2026, 8, 28, 8, .note),
            entry(2026, 10, 20, 8, .symptom),
            entry(2026, 10, 21, 8, .medication),
            entry(2026, 10, 22, 8, .note),
            entry(2026, 8, 27, 8, .note),
            entry(2026, 12, 18, 8, .note),
            entry(2026, 12, 25, 12, .note)
        ]
        let result = RecordsDeepeningPhase23.journalRolling56(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [3, 4])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 4])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [4, 7])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近56天与此前56天共 7 条日志"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比近56天比此前56天低 3.6 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("对照只看记录习惯"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比仍可能被连续五六周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalRollingBoundariesAndEmpty() {
        // 段边界逐条核：8/27 23 时窗口外、8/28 0 时此前段
        // 首日、10/22 23 时此前段末日、10/23 0 时近段首日、
        // 12/17 23 时近段末日、12/18 0 时今天。两段各 2 条
        // 2 天，有记占比相同，相差 0.0 个百分点。
        let result = RecordsDeepeningPhase23.journalRolling56(
            entries: [entry(2026, 8, 27, 23, .note),
                      entry(2026, 8, 28, 0, .note),
                      entry(2026, 10, 22, 23, .medication),
                      entry(2026, 10, 23, 0, .symptom),
                      entry(2026, 12, 17, 23, .note),
                      entry(2026, 12, 18, 0, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [4, 4])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.summaryLine.contains(
            "两段有记占比相同，相差 0.0 个百分点"))

        let empty = RecordsDeepeningPhase23.journalRolling56(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.recordedSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("日志近56天对照无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("久没记录不代表相关问题消失"))

        // 只有今天：窗口内为零，今天单列明示。
        let onlyToday = RecordsDeepeningPhase23.journalRolling56(
            entries: [entry(2026, 12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyToday.totalCount, 0)
        XCTAssertEqual(onlyToday.todayExcluded, 1)
        XCTAssertTrue(onlyToday.summaryLine.contains(
            "今天的 1 条还没过完完整日"))
    }
}
