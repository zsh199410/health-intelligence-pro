import XCTest
@testable import HealthCore

final class PulseWaveformMorphologyTests: XCTestCase {
    private func trace(fps: Int = 100, gap: Bool = false, flat: Bool = false) -> PulseArchive.Trace {
        let points = (0...12*fps).compactMap { i -> PulseArchive.Trace.Point? in
            let t = Double(i) / Double(fps)
            if gap && (5.1...5.4).contains(t) { return nil }
            let phase = t - floor(t)
            let triangle = phase <= 0.3 ? phase / 0.3 : (1 - phase) / 0.7
            return .init(seconds: t, intensity: 0.7 - (flat ? 0 : 0.02 * triangle))
        }
        return PulseArchive.Trace(channel: "red", points: points)!
    }
    func testKnownAsymmetricGeometryAndUnits() throws {
        guard case .available(let s) = PulseWaveformMorphology.analyze(trace(), referenceRate: 60) else { return XCTFail("Expected triangle geometry") }
        XCTAssertEqual(s.median(\.periodSeconds), 1, accuracy: 0.011)
        XCTAssertEqual(s.median(\.riseSeconds), 0.3, accuracy: 0.011)
        XCTAssertEqual(s.median(\.fallSeconds), 0.7, accuracy: 0.011)
        XCTAssertEqual(s.median(\.halfHeightWidthSeconds), 0.5, accuracy: 0.021)
        XCTAssertEqual(s.median(\.normalizedAreaSeconds), 0.5, accuracy: 0.011)
        XCTAssertEqual(s.median(\.relativeAmplitude), 0.02 / 0.7, accuracy: 0.00001)
        XCTAssertEqual(s.periodCV, 0, accuracy: 0.00001)
        XCTAssertEqual(s.adjacentSimilarity, 1, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(s.beats.count, 5)
    }
    func testSamplingGapsAndAmbiguityAreExplicitlyUnavailable() {
        XCTAssertEqual(PulseWaveformMorphology.analyze(trace(fps: 15), referenceRate: 60), .unavailable(.sampling))
        XCTAssertEqual(PulseWaveformMorphology.analyze(trace(gap: true), referenceRate: 60), .unavailable(.discontinuous))
        XCTAssertEqual(PulseWaveformMorphology.analyze(trace(flat: true), referenceRate: 60), .unavailable(.ambiguous))
        XCTAssertEqual(PulseWaveformMorphology.analyze(trace(), referenceRate: 90), .unavailable(.ambiguous))
        XCTAssertEqual(PulseWaveformMorphology.analyze(trace(), referenceRate: .nan), .unavailable(.invalid))
    }
    func testCamera24HzGeometryIsAvailable() throws {
        guard case .available(let s) = PulseWaveformMorphology.analyze(trace(fps: 24), referenceRate: 60) else { return XCTFail("Expected 24 Hz geometry") }
        XCTAssertEqual(s.median(\.riseSeconds), 0.3, accuracy: 0.05)
        XCTAssertGreaterThanOrEqual(s.beats.count, 5)
    }
    func testJittered60HzRemainsDescriptiveWithoutInventingPoints() throws {
        let original = trace(fps: 60)
        let jittered = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: original.points.enumerated().map { i, point in
            .init(seconds: point.seconds + (i == 0 ? 0 : 0.001 * sin(Double(i))), intensity: point.intensity)
        }))
        guard case .available(let s) = PulseWaveformMorphology.analyze(jittered, referenceRate: 60) else { return XCTFail("Expected time-aware geometry") }
        XCTAssertEqual(s.median(\.riseSeconds), 0.3, accuracy: 0.02)
        XCTAssertEqual(jittered.points.count, original.points.count)
    }
}
