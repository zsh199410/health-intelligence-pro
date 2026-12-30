import XCTest
@testable import HealthCore

final class PulseAmbientQualityTests: XCTestCase {
    func testUsesExistingThresholdsAndContact() {
        XCTAssertFalse(PulseAmbientQuality.suspected(contactFraction: 1, meanGreen: 0.12, meanBlue: 0.15))
        XCTAssertTrue(PulseAmbientQuality.suspected(contactFraction: 1, meanGreen: 0.13, meanBlue: 0.1))
        XCTAssertTrue(PulseAmbientQuality.suspected(contactFraction: 0.5, meanGreen: 0.03, meanBlue: 0.16))
        XCTAssertFalse(PulseAmbientQuality.suspected(contactFraction: 0.49, meanGreen: 0.2, meanBlue: 0.2))
        XCTAssertFalse(PulseAmbientQuality.suspected(contactFraction: 1, meanGreen: .nan, meanBlue: 0.2))
    }
    func testGapsBreakSuspiciousRun() throws {
        func frame(_ t: Double, _ contact: Bool = true) -> PPGCameraFrame {
            .init(timestamp: t, redLevel: 0.5, clippedFraction: 0, greenLevel: 0.2, blueLevel: 0.1, contact: contact)
        }
        let value = try XCTUnwrap(PulseAmbientQuality.assess([frame(0),frame(0.04),frame(0.08),frame(1),frame(1.04),frame(1.08,false)]))
        XCTAssertEqual(value.suspiciousFrameCount, 5)
        XCTAssertEqual(value.longestSuspiciousSeconds, 0.08, accuracy: 0.000001)
        XCTAssertNil(PulseAmbientQuality.assess([frame(0),frame(0)]))
    }
}
