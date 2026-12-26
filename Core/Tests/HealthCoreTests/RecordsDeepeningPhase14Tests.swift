import XCTest
@testable import HealthCore

final class RecordsDeepeningPhase14Tests: XCTestCase {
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

    // now = 2026-12-18 周五 12 时，窗口为 2025 年 12 月 18 日至
    // 2026 年 12 月 17 日共 365 个完整日（一月至十二月窗口天数
    // 31、28、31、30、31、30、31、31、30、31、30、31，十二月由
    // 2025 年 12 月 18–31 日 14 天与 2026 年 12 月 1–17 日 17 天
    // 合并），今天不进窗口。

    func testSymptomMonthCalendar() {
        // 2026 年一月至十二月各 1 条（每月 15 日），另 2025 年
        // 12 月 20 日 1 条跨年合并进十二月：逐月条数一月至
        // 十一月各 1、十二月 2，共 13 条；用药不进，
        // 窗口外/今天/未来各 1 条。
        var entries = (1...12).map { entry(2026, $0, 15, 8, .symptom) }
        entries += [
            entry(2025, 12, 20, 8, .symptom),
            entry(2026, 1, 16, 8, .medication),
            entry(2025, 12, 17, 8, .symptom),
            entry(2026, 12, 18, 8, .symptom),
            entry(2026, 12, 25, 12, .symptom)
        ]
        let result = RecordsDeepeningPhase14.symptomMonthCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.months.map(\.count),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2])
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.sharePercent),
                       [8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 15])
        XCTAssertEqual(result.totalCount, 13)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.months.last?.lineText.contains(
            "十二月：2 条（2 天） · 占全部 15%") ?? false)
        XCTAssertTrue(result.months.last?.lineText.contains(
            "该月窗口内 31 天里有记 2 天") ?? false)
        XCTAssertTrue(result.summaryLine.contains(
            "近 365 个完整日共 13 条症状记录（窗口内一月至十二月各 31、28、31、30、31、30、31、31、30、31、30、31 天）"))
        XCTAssertTrue(result.summaryLine.contains("占全部比例最高的是十二月"))
        XCTAssertTrue(result.summaryLine.contains("相差 7.7 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不同年份的同月合并"))
        XCTAssertTrue(result.summaryLine.contains("各月天数不同，条数和占比不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不一定是症状开始的时刻"))
        XCTAssertTrue(result.summaryLine.contains("不表示严重程度"))
        XCTAssertTrue(result.summaryLine.contains("某月没记不代表那个月没有症状"))
        XCTAssertTrue(result.summaryLine.contains("症状持续或加重请及时就医"))
        XCTAssertTrue(result.summaryLine.contains("另有 1 条在近 365 个完整日窗口之外"))
        XCTAssertTrue(result.summaryLine.contains("今天的 1 条还没过完完整日"))
        XCTAssertTrue(result.summaryLine.contains("有 1 条记录时间在未来"))
    }

    func testSymptomMonthBoundariesAndMissing() {
        // 2025/12/18 0 时窗口首日（十二月）、2026/1/1 0 时
        // （一月，真实时刻零点按所在日期归月）、2/28 23 时
        // （二月）、3/1 0 时（三月）；2025/12/17 23 时窗口外，
        // 2026/12/18 今天。四月至十一月缺月逐月点名。
        let entries = [
            entry(2025, 12, 18, 0, .symptom),
            entry(2026, 1, 1, 0, .symptom),
            entry(2026, 2, 28, 23, .symptom),
            entry(2026, 3, 1, 0, .symptom),
            entry(2025, 12, 17, 23, .symptom),
            entry(2026, 12, 18, 8, .symptom)
        ]
        let result = RecordsDeepeningPhase14.symptomMonthCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.months.map(\.count),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertEqual(result.months.map(\.sharePercent),
                       [25, 25, 25, 0, 0, 0, 0, 0, 0, 0, 0, 25])
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "四月、五月、六月、七月、八月、九月、十月、十一月暂无记录"))
        XCTAssertTrue(result.summaryLine.contains(
            "各有记录月份占全部比例相同，相差 0.0 个百分点"))

        // 只有一月：其余十一月逐月点名，空月占比为 0 而非 nil
        //（窗口内有记录时占比可算），且不报最高最低相差。
        let onlyJanuary = RecordsDeepeningPhase14.symptomMonthCalendar(
            entries: [entry(2026, 1, 10, 8, .symptom)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyJanuary.months.map(\.sharePercent),
                       [100, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertTrue(onlyJanuary.summaryLine.contains(
            "二月、三月、四月、五月、六月、七月、八月、九月、十月、十一月、十二月暂无记录"))
        XCTAssertFalse(onlyJanuary.summaryLine.contains("相差"))
        XCTAssertTrue(onlyJanuary.months[1].lineText.contains(
            "二月：没有记录"))

        // 空态占比 nil，不填零。
        let empty = RecordsDeepeningPhase14.symptomMonthCalendar(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.months.map(\.sharePercent),
                       [nil, nil, nil, nil, nil, nil,
                        nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("症状月份无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("没记不等于没有症状"))
    }

    func testJournalMonthCalendar() {
        // 全部类别都进：一月同日两条算一天，二月用药一条，
        // 三月笔记一条，十二月 2025/12/20 与 2026/12/15 两条
        // 跨年合并两天；共 6 条，窗口外/今天/未来各 1 条。
        let entries = [
            entry(2026, 1, 10, 8, .note), entry(2026, 1, 10, 9, .symptom),
            entry(2026, 2, 11, 7, .medication),
            entry(2026, 3, 12, 10, .note),
            entry(2025, 12, 20, 8, .note),
            entry(2026, 12, 15, 13, .symptom),
            entry(2025, 12, 17, 8, .note),
            entry(2026, 12, 18, 8, .note),
            entry(2026, 12, 25, 12, .note)
        ]
        let result = RecordsDeepeningPhase14.journalMonthCalendar(
            entries: entries, now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.months.map(\.count),
                       [2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(result.months.map(\.recordedDays),
                       [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        XCTAssertEqual(result.months.map(\.daysInWindow),
                       [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(result.months.map(\.sharePercent),
                       [33, 17, 17, 0, 0, 0, 0, 0, 0, 0, 0, 33])
        XCTAssertEqual(result.totalCount, 6)
        XCTAssertEqual(result.outsideWindowCount, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "近 365 个完整日共 6 条日志（窗口内一月至十二月各 31、28、31、30、31、30、31、31、30、31、30、31 天）"))
        XCTAssertTrue(result.summaryLine.contains(
            "占全部比例最高的是一月、十二月"))
        XCTAssertTrue(result.summaryLine.contains("最低的是二月、三月"))
        XCTAssertTrue(result.summaryLine.contains("相差 16.7 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("月份只看记录习惯"))
        XCTAssertTrue(result.summaryLine.contains("久没记录不代表相关问题消失"))
    }

    func testJournalMonthBoundariesAndEmpty() {
        // 2025/12/18 0 时窗口首日（十二月）、2026/1/1 0 时
        // （一月）；只有今天不进窗口。二月至十一月缺月点名。
        let result = RecordsDeepeningPhase14.journalMonthCalendar(
            entries: [entry(2025, 12, 18, 0, .note),
                      entry(2026, 1, 1, 0, .medication),
                      entry(2026, 12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(result.months.map(\.count),
                       [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "二月、三月、四月、五月、六月、七月、八月、九月、十月、十一月暂无记录"))

        let empty = RecordsDeepeningPhase14.journalMonthCalendar(
            entries: [], now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.months.map(\.sharePercent),
                       [nil, nil, nil, nil, nil, nil,
                        nil, nil, nil, nil, nil, nil])
        XCTAssertTrue(empty.summaryLine.contains("日志月份无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("久没记录不代表相关问题消失"))

        // 只有今天：窗口内为零，今天单列明示。
        let onlyToday = RecordsDeepeningPhase14.journalMonthCalendar(
            entries: [entry(2026, 12, 18, 8, .note)],
            now: date(2026, 12, 18, 12), calendar: calendar)
        XCTAssertEqual(onlyToday.totalCount, 0)
        XCTAssertEqual(onlyToday.todayExcluded, 1)
        XCTAssertTrue(onlyToday.summaryLine.contains("今天的 1 条还没过完完整日"))
    }
}
