import Foundation
import XCTest
@testable import HealthCore

/// 统一数据合同：无记录不补零、拒绝/失败/过期/部分覆盖各自明示，
/// 状态判定为纯函数，文案只陈述事实。
final class HealthDataContractTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_766_000_000)
    private let staleAfter: TimeInterval = 48 * 3600

    private func record(value: Double?, status: HealthMetricRecord.Status,
                        endOffset: TimeInterval = -3600,
                        coverage: Double? = nil) -> HealthMetricRecord {
        HealthMetricRecord(metric: "restingHeartRate", value: value,
                           unit: "次/分",
                           startDate: now.addingTimeInterval(endOffset),
                           endDate: now.addingTimeInterval(endOffset),
                           source: .appleWatch, aggregation: .median,
                           status: status, coverage: coverage,
                           updatedAt: now)
    }

    func testMissingValueStaysNilNeverZero() {
        let missing = record(value: nil, status: .missing)
        XCTAssertNil(missing.value)
        XCTAssertFalse(missing.hasDisplayableValue)
        XCTAssertTrue(missing.statusLine(now: now, staleAfter: staleAfter)
            .contains("暂无数据"))
    }

    func testClaimedAvailableWithoutValueDowngradesToMissing() {
        let downgraded = record(value: nil, status: .available)
        XCTAssertEqual(downgraded.status, .missing)
        XCTAssertNil(downgraded.value)
    }

    func testNonFiniteValueIsDropped() {
        let nan = record(value: .nan, status: .available)
        XCTAssertEqual(nan.status, .missing)
        XCTAssertNil(nan.value)
    }

    func testDeniedAndFailedDoNotCarryValue() {
        for status in [HealthMetricRecord.Status.denied, .failed,
                       .unavailable, .lowQuality] {
            let item = record(value: 62, status: status)
            XCTAssertNil(item.value, "\(status) 不应携带数值")
            XCTAssertFalse(item.hasDisplayableValue)
        }
        XCTAssertTrue(record(value: nil, status: .denied)
            .statusLine(now: now, staleAfter: staleAfter).contains("未授权"))
        XCTAssertTrue(record(value: nil, status: .failed)
            .statusLine(now: now, staleAfter: staleAfter).contains("读取失败"))
    }

    func testStaleKeepsValueWithExplicitWarning() {
        let old = record(value: 62, status: .available, endOffset: -72 * 3600)
        XCTAssertEqual(old.effectiveStatus(now: now, staleAfter: staleAfter), .stale)
        XCTAssertEqual(old.value, 62)
        XCTAssertTrue(old.hasDisplayableValue)
        XCTAssertTrue(old.statusLine(now: now, staleAfter: staleAfter)
            .contains("数据可能已过期"))
    }

    func testFreshRecordLineShowsSourceAndAggregation() {
        let fresh = record(value: 62, status: .available)
        XCTAssertEqual(fresh.effectiveStatus(now: now, staleAfter: staleAfter),
                       .available)
        let line = fresh.statusLine(now: now, staleAfter: staleAfter)
        XCTAssertTrue(line.contains("Apple Watch"))
        XCTAssertTrue(line.contains("中位数"))
    }

    func testPartialCoverageLineShowsPercent() {
        let partial = record(value: 62, status: .partial, coverage: 0.5)
        XCTAssertTrue(partial.statusLine(now: now, staleAfter: staleAfter)
            .contains("覆盖约 50%"))
    }

    func testCoverageIsClamped() {
        XCTAssertEqual(record(value: 1, status: .partial, coverage: 1.4).coverage, 1)
        XCTAssertEqual(record(value: 1, status: .partial, coverage: -0.2).coverage, 0)
    }

    func testResolverPrecedence() {
        XCTAssertEqual(HealthDataStatusResolver.resolve(
            value: 62, isAvailable: false, now: now), .unavailable)
        XCTAssertEqual(HealthDataStatusResolver.resolve(
            value: 62, isAuthorized: false, now: now), .denied)
        XCTAssertEqual(HealthDataStatusResolver.resolve(
            value: 62, readFailed: true, now: now), .failed)
        XCTAssertEqual(HealthDataStatusResolver.resolve(
            value: nil, now: now), .missing)
        XCTAssertEqual(HealthDataStatusResolver.resolve(
            value: 62, qualitySufficient: false, now: now), .lowQuality)
        XCTAssertEqual(HealthDataStatusResolver.resolve(
            value: 62, latestSampleEnd: now.addingTimeInterval(-72 * 3600),
            now: now, staleAfter: staleAfter), .stale)
        XCTAssertEqual(HealthDataStatusResolver.resolve(
            value: 62, coverage: 0.8,
            latestSampleEnd: now.addingTimeInterval(-3600),
            now: now, staleAfter: staleAfter), .partial)
        XCTAssertEqual(HealthDataStatusResolver.resolve(
            value: 62, coverage: 1,
            latestSampleEnd: now.addingTimeInterval(-3600),
            now: now, staleAfter: staleAfter), .available)
    }

    func testRecordFromReadingMissingAndFailed() {
        let missing = HealthDataStatusResolver.record(
            metric: "hrv", reading: nil, unit: "毫秒", now: now)
        XCTAssertEqual(missing.status, .missing)
        XCTAssertNil(missing.value)

        let failed = HealthDataStatusResolver.record(
            metric: "hrv", reading: nil, unit: "毫秒",
            readFailed: true, now: now)
        XCTAssertEqual(failed.status, .failed)

        let reading = MetricReading(id: "hrv", value: 48, unit: "毫秒",
                                    recordedAt: now.addingTimeInterval(-3600),
                                    source: "Apple Watch")
        let ok = HealthDataStatusResolver.record(
            metric: "hrv", reading: reading, unit: "毫秒",
            source: .appleWatch, now: now)
        XCTAssertEqual(ok.status, .available)
        XCTAssertEqual(ok.value, 48)
        XCTAssertEqual(ok.endDate, reading.recordedAt)
    }

    func testEndDateNeverBeforeStartDate() {
        let item = HealthMetricRecord(metric: "stepCount", value: 8000,
                                      unit: "步", startDate: now,
                                      endDate: now.addingTimeInterval(-60),
                                      source: .healthKit, aggregation: .sum,
                                      status: .available, updatedAt: now)
        XCTAssertEqual(item.endDate, now)
    }
}
