import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase3Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func entry(_ month: Int, _ day: Int, _ hour: Int) -> JournalEntry {
        JournalEntry(timestamp: date(month, day, hour), category: .note,
                     title: "记录", detail: "")
    }

    // MARK: 提醒时段建议（now = 2026-12-18 周五 12 时）

    func testReminderSuggestionEvening() {
        // 8 条：晚上 6 条（19/20/20/21/20/22 时，中位 20 时）、上午 2 条。
        let entries = [
            entry(12, 1, 19), entry(12, 3, 20), entry(12, 5, 20),
            entry(12, 7, 21), entry(12, 9, 20), entry(12, 11, 22),
            entry(12, 13, 8), entry(12, 15, 8)
        ]
        let result = SettingsDeepeningPhase3.reminderSuggestion(
            entries: entries, preferences: NotificationPreferences(),
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.sampleCount, 8)
        XCTAssertEqual(result.mainPeriodName, "晚上")
        XCTAssertEqual(result.mainPeriodShare ?? 0, 0.75, accuracy: 0.001)
        XCTAssertEqual(result.suggestedHour, 20)
        XCTAssertFalse(result.adjustedForQuietHours)
        XCTAssertTrue(result.detailLine.contains("75% 记在晚上"))
        XCTAssertTrue(result.detailLine.contains("建议把提醒放在 20:00 前后"))
    }

    func testReminderSuggestionAdjustedForQuietHours() {
        // 6 条全在 23 时，安静时段 23:00–7:00，顺延到 7 时。
        let entries = (1...6).map { entry(12, $0 * 2, 23) }
        let result = SettingsDeepeningPhase3.reminderSuggestion(
            entries: entries, preferences: NotificationPreferences(),
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.suggestedHour, 7)
        XCTAssertTrue(result.adjustedForQuietHours)
        XCTAssertTrue(result.detailLine.contains("落在安静时段内，已顺延到安静时段结束的 7:00"))
    }

    func testReminderSuggestionInsufficientSample() {
        // 3 条 + 1 条未来：样本不足不推荐，未来排除计数。
        let entries = [entry(12, 1, 20), entry(12, 3, 20),
                       entry(12, 5, 20), entry(12, 25, 20)]
        let result = SettingsDeepeningPhase3.reminderSuggestion(
            entries: entries, preferences: NotificationPreferences(),
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.sampleCount, 3)
        XCTAssertNil(result.suggestedHour)
        XCTAssertNil(result.mainPeriodName)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.detailLine.contains("先不推荐具体时刻"))
    }

    func testReminderSuggestionAllRemindersOff() {
        let entries = (1...6).map { entry(12, $0 * 2, 20) }
        let preferences = NotificationPreferences(
            pulseReminder: false, weeklyReportReminder: false,
            updateReminder: false)
        let result = SettingsDeepeningPhase3.reminderSuggestion(
            entries: entries, preferences: preferences,
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.suggestedHour, 20)
        XCTAssertTrue(result.detailLine.contains("三类提醒目前都关着"))
    }

    // MARK: 数据保留自检

    func testRetentionSelfCheckAllClear() {
        // 日志 10 条（最早 12 月 8 日、最近今天），覆盖无失败，
        // 无临时文件，今天已刷新：无提示项。
        let result = SettingsDeepeningPhase3.retentionSelfCheck(
            journalCount: 10,
            oldestJournalAt: date(12, 8), newestJournalAt: date(12, 18),
            recordedMetricCount: 28, readFailedMetricCount: 0,
            cleanableBytes: 0, lastRefreshedAt: date(12, 18),
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.rows.count, 4)
        XCTAssertEqual(result.attentionCount, 0)
        XCTAssertEqual(result.rows[0].statusText, "10 条")
        XCTAssertTrue(result.rows[0].detail.contains("最早一条是 10 天前记的"))
        XCTAssertTrue(result.rows[0].detail.contains("最近一条是今天记的"))
        XCTAssertEqual(result.rows[3].statusText, "今天已刷新")
        XCTAssertTrue(result.summaryText.contains("暂无需要处理项"))
    }

    func testRetentionSelfCheckAttentionItems() {
        // 日志最近一条 9 月 10 日（99 天前，超 90 天）、2 项读取失败、
        // 临时文件 150 MB、12 月 1 日刷新（17 天前）：四项都提示。
        let result = SettingsDeepeningPhase3.retentionSelfCheck(
            journalCount: 5,
            oldestJournalAt: date(9, 1), newestJournalAt: date(9, 10),
            recordedMetricCount: 26, readFailedMetricCount: 2,
            cleanableBytes: 150 * 1024 * 1024,
            lastRefreshedAt: date(12, 1),
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.attentionCount, 4)
        XCTAssertEqual(result.rows[1].statusText, "2 项读取失败")
        XCTAssertEqual(result.rows[2].statusText, "可清理 150 MB")
        XCTAssertEqual(result.rows[3].statusText, "17 天前刷新")
        XCTAssertTrue(result.summaryText.contains("4 项建议看一下"))
    }

    func testRetentionSelfCheckEmptyAndUnknown() {
        // 无日志、存储盘点中、尚未刷新：只有刷新一项提示。
        let result = SettingsDeepeningPhase3.retentionSelfCheck(
            journalCount: 0,
            oldestJournalAt: nil, newestJournalAt: nil,
            recordedMetricCount: 0, readFailedMetricCount: 0,
            cleanableBytes: nil, lastRefreshedAt: nil,
            now: date(12, 18), calendar: calendar)
        XCTAssertEqual(result.attentionCount, 1)
        XCTAssertEqual(result.rows[0].statusText, "暂无日志")
        XCTAssertFalse(result.rows[0].needsAttention)
        XCTAssertEqual(result.rows[2].statusText, "盘点中")
        XCTAssertEqual(result.rows[3].statusText, "尚未刷新")
        XCTAssertTrue(result.rows[3].needsAttention)
    }

    func testSizeText() {
        XCTAssertEqual(SettingsDeepeningPhase3.sizeText(512), "512 B")
        XCTAssertEqual(SettingsDeepeningPhase3.sizeText(2048), "2 KB")
        XCTAssertEqual(SettingsDeepeningPhase3.sizeText(1536), "1.5 KB")
        XCTAssertEqual(SettingsDeepeningPhase3.sizeText(150 * 1024 * 1024), "150 MB")
    }
}
