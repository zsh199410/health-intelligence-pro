import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase39Tests: XCTestCase {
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

    // now = 2026-12-18 周五 12 时，近168天为 2026 年 7 月 3 日
    // 至 12 月 17 日，此前168天为 1 月 16 日至 7 月 2 日，
    // 今天不进窗口。

    func testSymptomRolling168() {
        // 近168天逐条核：7/25 0 时（真实时刻零点按归日进近段）、
        // 12/8 同日两条算一天、12/17 23 时，共 4 条 3 天，
        // 有记占比 3/168 约 2%；此前168天：1/16 0 时、7/2 23 时，
        // 共 2 条 2 天，有记占比 2/168 约 1%。相差用未四舍五入
        // 值 (3-2)/168 约 0.6 个百分点。用药不进症状，
        // 窗口外/今天/未来各 1 条。
        let entries = [
            entry(2026, 7, 25, 0, .symptom),
            entry(2026, 12, 8, 8, .symptom),
            entry(2026, 12, 8, 9, .symptom),
            entry(2026, 12, 17, 23, .symptom),
            entry(2026, 1, 16, 0, .symptom),
            entry(2026, 7, 2, 23, .symptom),
            entry(2026, 12, 15, 8, .medication),
            entry(2026, 1, 15, 23, .symptom),
            entry(2026, 12, 18, 8, .symptom),
            entry(2026, 12, 18, 20, .symptom)
        ]
        let result = RecordsDeepeningPhase39.symptomRolling168(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [4, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 2])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [2, 1])
        XCTAssertEqual(result.totalCount, 6)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近168天：4 条（3 天） · 有记 3/168 天（2%）"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前168天：2 条（2 天） · 有记 2/168 天（1%）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近168天与此前168天共 6 条症状记录"))
        XCTAssertTrue(result.summaryLine.contains("今天不进窗口"))
        XCTAssertTrue(result.summaryLine.contains("滚动窗口"))
        XCTAssertTrue(result.summaryLine.contains("二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照不同"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比近168天比此前168天高 0.6 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("只描述记录分布"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比仍可能被连续二十一二十二周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains("不一定是症状开始的时刻"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("某段没记不代表那段没有症状"))
        XCTAssertTrue(result.summaryLine.contains("症状持续或加重请及时就医"))
        XCTAssertTrue(result.summaryLine.contains(
            "另有 1 条在近 336 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains("有 1 条记录时间在未来"))
    }

    func testSymptomRollingMissingSegmentAndEmpty() {
        // 只有近168天：此前段无记录占比 nil 不填零，明说不能
        // 对照、不报百分点相差。
        let onlyRecent = RecordsDeepeningPhase39.symptomRolling168(
            entries: [entry(2026, 7, 25, 0, .symptom),
                      entry(2026, 12, 17, 23, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyRecent.segments.map(\.count), [2, 0])
        XCTAssertEqual(onlyRecent.segments.map(\.recordedSharePercent),
                       [1, nil])
        XCTAssertTrue(onlyRecent.segments[1].lineText.contains(
            "此前168天：没有记录"))
        XCTAssertTrue(onlyRecent.summaryLine.contains(
            "此前168天没有记录，两段不能对照，不报相差"))
        XCTAssertFalse(onlyRecent.summaryLine.contains("个百分点"))

        // 只有此前168天：近段点名不能对照。
        let onlyPrior = RecordsDeepeningPhase39.symptomRolling168(
            entries: [entry(2026, 1, 16, 0, .symptom),
                      entry(2026, 7, 2, 23, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyPrior.segments.map(\.recordedSharePercent),
                       [nil, 1])
        XCTAssertTrue(onlyPrior.summaryLine.contains(
            "近168天没有记录，两段不能对照，不报相差"))

        // 空态两段占比 nil，不填零。
        let empty = RecordsDeepeningPhase39.symptomRolling168(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.recordedSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("症状近168天对照无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalRolling168() {
        // 全部类别逐条核：近168天笔记与用药同日两条算一天、
        // 另症状一条，共 3 条 2 天，有记占比 2/168 约 1%；
        // 此前168天四条四天，有记占比 4/168 约 2%。相差用
        // 未四舍五入值 (2-4)/168 约低 1.2 个百分点。
        // 窗口外/今天/未来各 1 条。
        let entries = [
            entry(2026, 12, 12, 8, .note),
            entry(2026, 12, 12, 9, .medication),
            entry(2026, 12, 16, 10, .symptom),
            entry(2026, 3, 13, 8, .note),
            entry(2026, 6, 30, 8, .symptom),
            entry(2026, 7, 1, 8, .medication),
            entry(2026, 7, 2, 8, .note),
            entry(2026, 1, 15, 8, .note),
            entry(2026, 12, 18, 8, .note),
            entry(2026, 12, 25, 12, .note)
        ]
        let result = RecordsDeepeningPhase39.journalRolling168(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [3, 4])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 4])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [1, 2])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近168天与此前168天共 7 条日志"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比近168天比此前168天低 1.2 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("对照只看记录习惯"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比仍可能被连续二十一二十二周的记录左右"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalRollingBoundariesAndEmpty() {
        // 段边界逐条核：1/15 23 时窗口外、1/16 0 时此前段
        // 首日、7/2 23 时此前段末日、7/3 0 时近段首日、
        // 12/17 23 时近段末日、12/18 0 时今天。两段各 2 条
        // 2 天，有记占比相同，相差 0.0 个百分点。
        let result = RecordsDeepeningPhase39.journalRolling168(
            entries: [entry(2026, 1, 15, 23, .note),
                      entry(2026, 1, 16, 0, .note),
                      entry(2026, 7, 2, 23, .medication),
                      entry(2026, 7, 3, 0, .symptom),
                      entry(2026, 12, 17, 23, .note),
                      entry(2026, 12, 18, 0, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [1, 1])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.summaryLine.contains(
            "两段有记占比相同，相差 0.0 个百分点"))

        let empty = RecordsDeepeningPhase39.journalRolling168(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.recordedSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("日志近168天对照无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("久没记录不代表相关问题消失"))

        // 只有今天：窗口内为零，今天单列明示。
        let onlyToday = RecordsDeepeningPhase39.journalRolling168(
            entries: [entry(2026, 12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyToday.totalCount, 0)
        XCTAssertEqual(onlyToday.todayExcluded, 1)
        XCTAssertTrue(onlyToday.summaryLine.contains(
            "今天的 1 条还没过完完整日"))
    }
}
