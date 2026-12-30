import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase16Tests: XCTestCase {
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

    // now = 2026-12-18 周五 12 时，近7天为 2026 年 12 月 11 日
    // 至 12 月 17 日，此前7天为 12 月 4 日至 12 月 10 日，
    // 今天不进窗口。

    func testSymptomRolling7() {
        // 近7天逐条核：12/11 0 时（真实时刻零点按归日进近段）、
        // 12/14 同日两条算一天、12/17 23 时，共 4 条 3 天，
        // 有记占比 3/7 约 43%；此前7天：12/4 0 时、12/10 23 时，
        // 共 2 条 2 天，有记占比 2/7 约 29%。相差用未四舍五入
        // 值 (3-2)/7 约 14.3 个百分点。用药不进症状，
        // 窗口外/今天/未来各 1 条。
        let entries = [
            entry(2026, 12, 11, 0, .symptom),
            entry(2026, 12, 14, 8, .symptom),
            entry(2026, 12, 14, 9, .symptom),
            entry(2026, 12, 17, 23, .symptom),
            entry(2026, 12, 4, 0, .symptom),
            entry(2026, 12, 10, 23, .symptom),
            entry(2026, 12, 15, 8, .medication),
            entry(2026, 12, 3, 23, .symptom),
            entry(2026, 12, 18, 8, .symptom),
            entry(2026, 12, 18, 20, .symptom)
        ]
        let result = RecordsDeepeningPhase16.symptomRolling7(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [4, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [3, 2])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [43, 29])
        XCTAssertEqual(result.totalCount, 6)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.segments[0].lineText.contains(
            "近7天：4 条（3 天） · 有记 3/7 天（43%）"))
        XCTAssertTrue(result.segments[1].lineText.contains(
            "此前7天：2 条（2 天） · 有记 2/7 天（29%）"))
        XCTAssertTrue(result.summaryLine.contains(
            "近7天与此前7天共 6 条症状记录"))
        XCTAssertTrue(result.summaryLine.contains("今天不进窗口"))
        XCTAssertTrue(result.summaryLine.contains("滚动窗口"))
        XCTAssertTrue(result.summaryLine.contains("十五期近30天对照不同"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比近7天比此前7天高 14.3 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("只描述记录分布"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比更易被单次记录左右"))
        XCTAssertTrue(result.summaryLine.contains("不一定是症状开始的时刻"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("某段没记不代表那段没有症状"))
        XCTAssertTrue(result.summaryLine.contains("症状持续或加重请及时就医"))
        XCTAssertTrue(result.summaryLine.contains(
            "另有 1 条在近 14 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains("有 1 条记录时间在未来"))
    }

    func testSymptomRollingMissingSegmentAndEmpty() {
        // 只有近7天：此前段无记录占比 nil 不填零，明说不能
        // 对照、不报百分点相差。
        let onlyRecent = RecordsDeepeningPhase16.symptomRolling7(
            entries: [entry(2026, 12, 11, 0, .symptom),
                      entry(2026, 12, 17, 23, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyRecent.segments.map(\.count), [2, 0])
        XCTAssertEqual(onlyRecent.segments.map(\.recordedSharePercent),
                       [29, nil])
        XCTAssertTrue(onlyRecent.segments[1].lineText.contains(
            "此前7天：没有记录"))
        XCTAssertTrue(onlyRecent.summaryLine.contains(
            "此前7天没有记录，两段不能对照，不报相差"))
        XCTAssertFalse(onlyRecent.summaryLine.contains("个百分点"))

        // 只有此前7天：近段点名不能对照。
        let onlyPrior = RecordsDeepeningPhase16.symptomRolling7(
            entries: [entry(2026, 12, 4, 0, .symptom),
                      entry(2026, 12, 10, 23, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyPrior.segments.map(\.recordedSharePercent),
                       [nil, 29])
        XCTAssertTrue(onlyPrior.summaryLine.contains(
            "近7天没有记录，两段不能对照，不报相差"))

        // 空态两段占比 nil，不填零。
        let empty = RecordsDeepeningPhase16.symptomRolling7(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.recordedSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("症状近7天对照无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalRolling7() {
        // 全部类别逐条核：近7天笔记与用药同日两条算一天、
        // 另症状一条，共 3 条 2 天，有记占比 2/7 约 29%；
        // 此前7天四条四天，有记占比 4/7 约 57%。相差用
        // 未四舍五入值 (2-4)/7 约低 28.6 个百分点。
        // 窗口外/今天/未来各 1 条。
        let entries = [
            entry(2026, 12, 12, 8, .note),
            entry(2026, 12, 12, 9, .medication),
            entry(2026, 12, 16, 10, .symptom),
            entry(2026, 12, 4, 8, .note),
            entry(2026, 12, 6, 8, .symptom),
            entry(2026, 12, 8, 8, .medication),
            entry(2026, 12, 10, 8, .note),
            entry(2026, 12, 3, 8, .note),
            entry(2026, 12, 18, 8, .note),
            entry(2026, 12, 25, 12, .note)
        ]
        let result = RecordsDeepeningPhase16.journalRolling7(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [3, 4])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 4])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [29, 57])
        XCTAssertEqual(result.totalCount, 7)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近7天与此前7天共 7 条日志"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比近7天比此前7天低 28.6 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("对照只看记录习惯"))
        XCTAssertTrue(result.summaryLine.contains(
            "有记占比更易被单次记录左右"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalRollingBoundariesAndEmpty() {
        // 段边界逐条核：12/3 23 时窗口外、12/4 0 时此前段
        // 首日、12/10 23 时此前段末日、12/11 0 时近段首日、
        // 12/17 23 时近段末日、12/18 0 时今天。两段各 2 条
        // 2 天，有记占比相同，相差 0.0 个百分点。
        let result = RecordsDeepeningPhase16.journalRolling7(
            entries: [entry(2026, 12, 3, 23, .note),
                      entry(2026, 12, 4, 0, .note),
                      entry(2026, 12, 10, 23, .medication),
                      entry(2026, 12, 11, 0, .symptom),
                      entry(2026, 12, 17, 23, .note),
                      entry(2026, 12, 18, 0, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.segments.map(\.count), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedDays), [2, 2])
        XCTAssertEqual(result.segments.map(\.recordedSharePercent), [29, 29])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 0)
        XCTAssertTrue(result.summaryLine.contains(
            "两段有记占比相同，相差 0.0 个百分点"))

        let empty = RecordsDeepeningPhase16.journalRolling7(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.segments.map(\.recordedSharePercent),
                       [nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("日志近7天对照无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("久没记录不代表相关问题消失"))

        // 只有今天：窗口内为零，今天单列明示。
        let onlyToday = RecordsDeepeningPhase16.journalRolling7(
            entries: [entry(2026, 12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyToday.totalCount, 0)
        XCTAssertEqual(onlyToday.todayExcluded, 1)
        XCTAssertTrue(onlyToday.summaryLine.contains(
            "今天的 1 条还没过完完整日"))
    }
}
