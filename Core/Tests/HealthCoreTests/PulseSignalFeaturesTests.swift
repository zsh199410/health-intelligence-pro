import XCTest
@testable import HealthCore

final class PulseSignalFeaturesTests: XCTestCase {
    func testMedianAndSegmentCoverage() throws {
        let f = try XCTUnwrap(PulseSignalFeatures(intervalsSeconds: [0.8, 0.9, 0.7, 0.8, 0.8]))
        XCTAssertEqual(f.medianMilliseconds, 800, accuracy: 0.0001)
        XCTAssertEqual(f.segmentDuration, 4, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(f.coverage(of: 8)), 0.5, accuracy: 0.0001)
        XCTAssertNil(f.coverage(of: 3))
        XCTAssertEqual(try JSONDecoder().decode(PulseSignalFeatures.self, from: JSONEncoder().encode(f)), f)
    }
    func testInvalidIntervalsAndConstantVariation() throws {
        XCTAssertNil(PulseSignalFeatures(intervalsSeconds: [0.8, 0.8]))
        XCTAssertNil(PulseSignalFeatures(intervalsSeconds: [0.8, 0.8, 0.8, 0.8, .nan]))
        let f = try XCTUnwrap(PulseSignalFeatures(intervalsSeconds: Array(repeating: 0.8, count: 10)))
        XCTAssertEqual(f.coefficientOfVariation, 0, accuracy: 0.0001)
    }
}
