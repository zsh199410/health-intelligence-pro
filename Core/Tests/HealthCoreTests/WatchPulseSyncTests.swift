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
        XCTAssertEqual(done.totalElapsedDays, 40)
        XCTAssertEqual(done.phase, .complete)
        XCTAssertTrue(done.headline.contains("已满约 30 天"))
        XCTAssertTrue(done.detailText.contains("不等于血压正常"))
        XCTAssertEqual(status.phase, .accumulating)
        XCTAssertTrue(status.headline.contains("攒基线中"))
        let day90 = calendar.date(byAdding: .day, value: 90, to: enabled)!
        let established = HypertensionBaseline.status(now: day90, enabled: enabled, calendar: calendar)
        XCTAssertEqual(established.phase, .established)
        XCTAssertTrue(established.detailText.contains("以手表系统为准"))
        // 2026-12-16 is 30 days after the 2026-11-16 enablement.
        let dec16 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16))!
        XCTAssertTrue(HypertensionBaseline.status(now: dec16, enabled: enabled, calendar: calendar).isBaselineComplete)
    }
}
