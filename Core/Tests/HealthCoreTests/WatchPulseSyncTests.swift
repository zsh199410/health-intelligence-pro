import XCTest
@testable import HealthCore

final class WatchPulseSyncTests: XCTestCase {
    func testApplicationContextRoundTrip() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let payload = WatchPulseSync(rate: 72, tendency: "气虚质", date: date)
        let decoded = payload.flatMap { WatchPulseSync(applicationContext: $0.applicationContext) }
        XCTAssertEqual(decoded, payload)
    }

    func testInvalidPayloadRejected() {
        XCTAssertNil(WatchPulseSync(rate: 10, tendency: nil, date: Date()))
        XCTAssertNil(WatchPulseSync(applicationContext: ["pulseRate": 72.0]))
        XCTAssertNil(WatchPulseSync(applicationContext: [:]))
    }

    func testHypertensionBaselineEstimate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let enabled = calendar.date(from: DateComponents(year: 2026, month: 11, day: 16))!
        let day10 = calendar.date(byAdding: .day, value: 10, to: enabled)!
        let status = HypertensionBaseline.status(now: day10, enabled: enabled, calendar: calendar)
        XCTAssertEqual(status.elapsedDays, 10)
        XCTAssertEqual(status.remainingDays, 20)
        XCTAssertFalse(status.isBaselineComplete)
        let day40 = calendar.date(byAdding: .day, value: 40, to: enabled)!
        let done = HypertensionBaseline.status(now: day40, enabled: enabled, calendar: calendar)
        XCTAssertTrue(done.isBaselineComplete)
        XCTAssertEqual(done.elapsedDays, 30)
    }
}
