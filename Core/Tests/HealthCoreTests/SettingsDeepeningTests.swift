import XCTest
@testable import HealthCore

final class SettingsDeepeningTests: XCTestCase {

    func testDefaultsAndSummary() {
        let prefs = NotificationPreferences()
        XCTAssertEqual(prefs.enabledCount, 1)
        XCTAssertTrue(prefs.updateReminder)
        XCTAssertEqual(prefs.quietDurationHours, 8) // 23→7 跨午夜
        XCTAssertTrue(prefs.summaryText.contains("已开启 1 类提醒（版本更新）"))
        XCTAssertTrue(prefs.summaryText.contains("安静时段 23:00–7:00（共 8 小时）"))
    }

    func testQuietHoursWrapMidnight() {
        let prefs = NotificationPreferences(quietStartHour: 23, quietEndHour: 7)
        XCTAssertTrue(prefs.isQuiet(hour: 23))
        XCTAssertTrue(prefs.isQuiet(hour: 0))
        XCTAssertTrue(prefs.isQuiet(hour: 6))
        XCTAssertFalse(prefs.isQuiet(hour: 7))
        XCTAssertFalse(prefs.isQuiet(hour: 22))
    }

    func testQuietHoursSameDayAndUnset() {
        let day = NotificationPreferences(quietStartHour: 13, quietEndHour: 15)
        XCTAssertEqual(day.quietDurationHours, 2)
        XCTAssertTrue(day.isQuiet(hour: 14))
        XCTAssertFalse(day.isQuiet(hour: 15))
        let unset = NotificationPreferences(quietStartHour: 8, quietEndHour: 8)
        XCTAssertFalse(unset.hasQuietHours)
        XCTAssertEqual(unset.quietDurationHours, 0)
        XCTAssertFalse(unset.isQuiet(hour: 8))
        XCTAssertEqual(unset.quietText, "未设置安静时段")
    }

    func testHourClampingAndAllOff() {
        let prefs = NotificationPreferences(
            pulseReminder: false, weeklyReportReminder: false,
            updateReminder: false, quietStartHour: 99, quietEndHour: -3)
        XCTAssertEqual(prefs.quietStartHour, 23)
        XCTAssertEqual(prefs.quietEndHour, 0)
        XCTAssertEqual(prefs.enabledCount, 0)
        XCTAssertTrue(prefs.summaryText.contains("三类提醒均已关闭"))
    }

    func testAllOnSummaryNames() {
        let prefs = NotificationPreferences(
            pulseReminder: true, weeklyReportReminder: true,
            updateReminder: true)
        XCTAssertEqual(prefs.enabledCount, 3)
        XCTAssertTrue(prefs.summaryText.contains("把脉复测、周报、版本更新"))
    }

    func testRetentionPolicyRows() {
        XCTAssertEqual(DataRetentionPolicy.rows.count, 6)
        XCTAssertTrue(DataRetentionPolicy.rows.contains {
            $0.title == "Apple 健康数据" && $0.detail.contains("只读不写")
        })
        XCTAssertTrue(DataRetentionPolicy.summaryText.contains("不设自动过期删除"))
        // 每行都写清保留口径，不留空。
        XCTAssertTrue(DataRetentionPolicy.rows.allSatisfy {
            !$0.retention.isEmpty && !$0.detail.isEmpty
        })
    }

    func testVersionHistoryDescendingAndCurrent() {
        let builds = VersionHistory.entries.map(\.build)
        XCTAssertEqual(builds, builds.sorted(by: >))
        XCTAssertEqual(Set(builds).count, builds.count)
        XCTAssertTrue(VersionHistory.currentText(build: 78).contains("已在下方历史中标记"))
        XCTAssertTrue(VersionHistory.currentText(build: 79).contains("比下方记录的最新 Build 78 更新"))
        XCTAssertTrue(VersionHistory.currentText(build: 60).contains("早于下方记录范围"))
        XCTAssertEqual(VersionHistory.currentText(build: nil), "当前构建号不可用")
    }
}
