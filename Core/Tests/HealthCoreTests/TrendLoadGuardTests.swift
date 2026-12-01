import XCTest
@testable import HealthCore

/// Build 31 (GPT 7301487284): the trend-load generation guard, extracted
/// from `HealthViewModel.loadTrend` so the "selection change vs task
/// start" window-mismatch behaviour is unit-testable.
final class TrendLoadGuardTests: XCTestCase {
    func testFirstGenerationIsCurrentUntilSuperseded() {
        var loadGuard = TrendLoadGuard()
        let first = loadGuard.begin(id: "hrv")
        XCTAssertTrue(loadGuard.isCurrent(id: "hrv", generation: first))
        let second = loadGuard.begin(id: "hrv")
        XCTAssertFalse(loadGuard.isCurrent(id: "hrv", generation: first))
        XCTAssertTrue(loadGuard.isCurrent(id: "hrv", generation: second))
    }

    func testSelectionChangeInvalidatesInFlightLoad() {
        // The user requests 30 days, then switches to 7 days while the
        // 30-day request is still in flight. The 30-day response must be
        // discarded when it arrives; only the 7-day generation is current.
        var loadGuard = TrendLoadGuard()
        let thirtyDay = loadGuard.begin(id: "heartRateRecoveryOneMinute")
        let sevenDay = loadGuard.begin(id: "heartRateRecoveryOneMinute")
        XCTAssertNotEqual(thirtyDay, sevenDay)
        XCTAssertFalse(loadGuard.isCurrent(id: "heartRateRecoveryOneMinute", generation: thirtyDay))
        XCTAssertTrue(loadGuard.isCurrent(id: "heartRateRecoveryOneMinute", generation: sevenDay))
    }

    func testDifferentMetricsAreIndependent() {
        var loadGuard = TrendLoadGuard()
        let hrv = loadGuard.begin(id: "hrv")
        let recovery = loadGuard.begin(id: "heartRateRecoveryOneMinute")
        // Starting a load for one metric never invalidates another's.
        XCTAssertTrue(loadGuard.isCurrent(id: "hrv", generation: hrv))
        XCTAssertTrue(loadGuard.isCurrent(id: "heartRateRecoveryOneMinute", generation: recovery))
        _ = loadGuard.begin(id: "hrv")
        XCTAssertFalse(loadGuard.isCurrent(id: "hrv", generation: hrv))
        XCTAssertTrue(loadGuard.isCurrent(id: "heartRateRecoveryOneMinute", generation: recovery))
    }

    func testUnknownIdAndGenerationAreNotCurrent() {
        let loadGuard = TrendLoadGuard()
        XCTAssertFalse(loadGuard.isCurrent(id: "hrv", generation: 1))
        XCTAssertFalse(loadGuard.isCurrent(id: "hrv", generation: 0))
    }
}
