import XCTest
@testable import HealthCore

final class PulseHandComparisonTests: XCTestCase {
    private func record(_ hand: PulseMeasurementSession.MeasurementHand?, time: Double, duration: Double = 12, rate: Double = 76) -> PulseMeasurementSession.Optical {
        let t = Date(timeIntervalSince1970: time)
        return .init(rate: rate, start: t, end: t.addingTimeInterval(duration), peakCount: 13, coefficientOfVariation: 0.06, channel: "red", coverage: 0.95, hand: hand)
    }
    func testExplicitIndependentHandsOnly() {
        let left = record(.left, time: 100)
        XCTAssertEqual(PulseHandComparison.absoluteDifference(left: left, right: record(.right, time: 145, rate: 78)), 2)
        XCTAssertNil(PulseHandComparison.absoluteDifference(left: left, right: record(nil, time: 145)))
        XCTAssertNil(PulseHandComparison.absoluteDifference(left: left, right: record(.right, time: 105)))
        XCTAssertNil(PulseHandComparison.absoluteDifference(left: left, right: record(.right, time: 145, duration: 30)))
        XCTAssertNil(PulseHandComparison.absoluteDifference(left: left, right: record(.right, time: 701)))
    }
}
