import XCTest
@testable import HealthCore

final class PPGCaptureSafetyTests: XCTestCase {
    func testStallBeforeAndDuringAcquisition() {
        XCTAssertNil(PPGCaptureSafety.failure(now: 11, started: 10, lastFrame: nil))
        XCTAssertEqual(PPGCaptureSafety.failure(now: 11.5, started: 10, lastFrame: nil), .stalledFrames)
        XCTAssertEqual(PPGCaptureSafety.failure(now: 15, started: 10, lastFrame: 13.5), .stalledFrames)
        XCTAssertNil(PPGCaptureSafety.failure(now: 40, started: 10, lastFrame: 39.9))
    }
    func testIlluminationLimitAndInvalidClocks() {
        XCTAssertEqual(PPGCaptureSafety.failure(now: 55, started: 10, lastFrame: 55), .illuminationLimit)
        XCTAssertEqual(PPGCaptureSafety.failure(now: .nan, started: 10, lastFrame: nil), .invalidClock)
        XCTAssertEqual(PPGCaptureSafety.failure(now: 11, started: 10, lastFrame: 12), .invalidClock)
        XCTAssertEqual(PPGCaptureSafety.failure(now: 9, started: 10, lastFrame: nil), .invalidClock)
    }
}
