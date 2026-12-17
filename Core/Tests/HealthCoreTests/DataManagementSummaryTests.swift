import XCTest
@testable import HealthCore

/// Build 75 线B：设置与数据管理纯逻辑。文案与数值逐字核对，
/// 存储大小期望值已用等价算法复算。
final class DataManagementSummaryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: 授权自检

    func testSelfCheckRowsCoverHealthAndCamera() {
        let rows = AuthorizationSelfCheck.rows(
            healthState: .authorizedWithData, cameraStatus: .authorized)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0].title, "Apple 健康读取")
        XCTAssertEqual(rows[0].statusText, "已授权，有真实记录")
        XCTAssertFalse(rows[0].needsAttention)
        XCTAssertEqual(rows[1].title, "相机（把脉采集）")
        XCTAssertEqual(rows[1].statusText, "已授权")
        XCTAssertFalse(rows[1].needsAttention)
    }

    func testRequestedNoDataPointsToSystemSettingsWithoutClaimingDenial() {
        let row = AuthorizationSelfCheck.rows(
            healthState: .requestedNoData, cameraStatus: .notDetermined)[0]
        XCTAssertEqual(row.statusText, "暂无可读取记录")
        XCTAssertEqual(row.action, .openSystemSettings)
        XCTAssertTrue(row.needsAttention)
        XCTAssertTrue(row.detail.contains("不允许 App 区分"))
        XCTAssertTrue(row.detail.contains("没有记录不等于身体正常"))
    }

    func testNotDeterminedHealthRequestsInApp() {
        let row = AuthorizationSelfCheck.rows(
            healthState: .notDetermined, cameraStatus: .denied)
        XCTAssertEqual(row[0].action, .requestHealthAccess)
        XCTAssertEqual(row[1].statusText, "已被拒绝")
        XCTAssertEqual(row[1].action, .openSystemSettings)
        XCTAssertTrue(row[1].detail.contains("无法再次弹出询问"))
    }

    func testCameraRestrictedHasNoSettingsAction() {
        let row = AuthorizationSelfCheck.rows(
            healthState: .readFailed, cameraStatus: .restricted)
        XCTAssertEqual(row[0].statusText, "读取失败")
        XCTAssertEqual(row[1].statusText, "受系统限制")
        XCTAssertEqual(row[1].action, .none)
        XCTAssertTrue(row[1].needsAttention)
    }

    // MARK: 数据覆盖

    func testCoverageCountsAndSummaryText() {
        let catalog = [("heartRate", "心率"), ("hrv", "心率变异性（HRV）"),
                       ("bloodGlucose", "血糖"), ("vo2Max", "心肺适能 VO₂max")]
        let summary = MetricCoverage.summarize(
            catalog: catalog,
            recordedAtByID: ["heartRate": now.addingTimeInterval(-1800),
                             "hrv": now.addingTimeInterval(-3 * 86400)],
            failedIDs: ["vo2Max"],
            now: now)
        XCTAssertEqual(summary.totalCount, 4)
        XCTAssertEqual(summary.recordedCount, 2)
        XCTAssertEqual(summary.noRecordCount, 1)
        XCTAssertEqual(summary.readFailedCount, 1)
        XCTAssertEqual(summary.summaryText,
                       "4 项指标：2 项有记录，1 项暂无记录，1 项读取失败")
        XCTAssertEqual(summary.freshestRecordedAt, now.addingTimeInterval(-1800))
        XCTAssertEqual(summary.entries[0].status.title, "近 1 小时内有记录")
        XCTAssertEqual(summary.entries[1].status.title, "近 7 天有记录")
        XCTAssertEqual(summary.entries[2].status.title, "暂无记录")
        XCTAssertEqual(summary.entries[3].status.title, "读取失败")
    }

    func testCoverageFailureOverridesStaleRecord() {
        // 本轮抛错时即使有旧记录时间，也不能报「有记录」。
        let summary = MetricCoverage.summarize(
            catalog: [("heartRate", "心率")],
            recordedAtByID: ["heartRate": now.addingTimeInterval(-60)],
            failedIDs: ["heartRate"],
            now: now)
        XCTAssertEqual(summary.recordedCount, 0)
        XCTAssertEqual(summary.readFailedCount, 1)
        XCTAssertNil(summary.freshestRecordedAt)
        XCTAssertEqual(summary.summaryText, "1 项指标：0 项有记录，1 项读取失败")
    }

    func testCoverageAgeBucketsAndFutureClamp() {
        XCTAssertEqual(MetricCoverageStatus.recorded(ageSeconds: 3599).title,
                       "近 1 小时内有记录")
        XCTAssertEqual(MetricCoverageStatus.recorded(ageSeconds: 3600).title,
                       "今天有记录")
        XCTAssertEqual(MetricCoverageStatus.recorded(ageSeconds: 86399).title,
                       "今天有记录")
        XCTAssertEqual(MetricCoverageStatus.recorded(ageSeconds: 86400).title,
                       "近 7 天有记录")
        XCTAssertEqual(MetricCoverageStatus.recorded(ageSeconds: 7 * 86400).title,
                       "最近记录在 7 天前")
        let summary = MetricCoverage.summarize(
            catalog: [("heartRate", "心率")],
            recordedAtByID: ["heartRate": now.addingTimeInterval(600)],
            failedIDs: [], now: now)
        XCTAssertEqual(summary.entries[0].status, .recorded(ageSeconds: 0))
    }

    func testCoverageEmptyCatalog() {
        let summary = MetricCoverage.summarize(
            catalog: [], recordedAtByID: [:], failedIDs: [], now: now)
        XCTAssertEqual(summary.totalCount, 0)
        XCTAssertEqual(summary.summaryText, "0 项指标：0 项有记录")
        XCTAssertNil(summary.freshestRecordedAt)
    }

    // MARK: 存储占用

    func testStorageSizeText() {
        XCTAssertEqual(StorageSizeText.format(0), "0 B")
        XCTAssertEqual(StorageSizeText.format(-5), "0 B")
        XCTAssertEqual(StorageSizeText.format(1023), "1023 B")
        XCTAssertEqual(StorageSizeText.format(1024), "1.0 KB")
        XCTAssertEqual(StorageSizeText.format(1536), "1.5 KB")
        XCTAssertEqual(StorageSizeText.format(1_048_576), "1.0 MB")
        XCTAssertEqual(StorageSizeText.format(7_626_434), "7.3 MB")
        XCTAssertEqual(StorageSizeText.format(1_073_741_824), "1.0 GB")
    }

    func testStorageSummaryCleanableExcludesUserData() {
        let summary = StorageSummary(entries: [
            StorageEntry(name: "健康日志", byteCount: 2048, kind: .userData),
            StorageEntry(name: "把脉档案", byteCount: 1_048_576, kind: .userData),
            StorageEntry(name: "临时文件", byteCount: 7_626_434, kind: .temporaryArtifact)
        ])
        XCTAssertEqual(summary.totalBytes, 2048 + 1_048_576 + 7_626_434)
        XCTAssertEqual(summary.cleanableBytes, 7_626_434)
        XCTAssertEqual(summary.cleanableText, "7.3 MB")
    }

    // MARK: 更新结论

    func testUpdateOutcomeThreeWays() {
        XCTAssertEqual(UpdateCheckOutcome.classify(installedBuild: 74, remoteBuild: 75),
                       .updateAvailable(remoteBuild: 75))
        XCTAssertEqual(UpdateCheckOutcome.classify(installedBuild: 74, remoteBuild: 74),
                       .sameBuild(remoteBuild: 74))
        XCTAssertEqual(UpdateCheckOutcome.classify(installedBuild: 75, remoteBuild: 74),
                       .remoteOlder(remoteBuild: 74))
        XCTAssertEqual(UpdateCheckOutcome.sameBuild(remoteBuild: 74)
            .detail(installedBuild: 74),
            "NAS 最新 Build 74，与当前安装一致。")
        // NAS 更旧时绝不能再写「一致」。
        let older = UpdateCheckOutcome.remoteOlder(remoteBuild: 74)
            .detail(installedBuild: 75)
        XCTAssertEqual(older, "当前安装 Build 75，比 NAS 上的 Build 74 更新，无需下载。")
        XCTAssertFalse(older.contains("一致"))
    }

    func testLastCheckedText() {
        XCTAssertEqual(LastCheckedText.text(lastCheckedAt: nil, now: now), "尚未检查过")
        XCTAssertEqual(LastCheckedText.text(
            lastCheckedAt: now.addingTimeInterval(-30), now: now), "上次检查：刚刚")
        XCTAssertEqual(LastCheckedText.text(
            lastCheckedAt: now.addingTimeInterval(-600), now: now), "上次检查：10 分钟前")
        XCTAssertEqual(LastCheckedText.text(
            lastCheckedAt: now.addingTimeInterval(-7200), now: now), "上次检查：2 小时前")
        XCTAssertEqual(LastCheckedText.text(
            lastCheckedAt: now.addingTimeInterval(-2 * 86400), now: now), "上次检查：2 天前")
        XCTAssertEqual(LastCheckedText.text(
            lastCheckedAt: now.addingTimeInterval(300), now: now), "上次检查：刚刚")
    }
}
