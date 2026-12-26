import XCTest
@testable import HealthCore

final class PulseWaveformComparisonTests: XCTestCase {
    private func entry(fps: Int = 30, complete: Bool = true) throws -> PulseArchive.Entry {
        let t = Date(timeIntervalSince1970: 100)
        let optical = PulseMeasurementSession.Optical(rate: 60, start: t, end: t.addingTimeInterval(12), peakCount: 12, coefficientOfVariation: 0.02, channel: "red", coverage: 1, hand: .left)
        let points = (0...12*fps).map { i -> PulseArchive.Trace.Point in
            let seconds = Double(i) / Double(fps), phase = seconds - floor(seconds)
            return .init(seconds: seconds, intensity: 0.7 - 0.02 * (phase < 0.3 ? phase / 0.3 : (1 - phase) / 0.7))
        }
        let trace = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: complete ? points : Array(points.dropLast())))
        return .init(optical: optical, waveform: nil, trace: trace)
    }
    func testExactOriginalSamplesAndIncompleteRejection() throws {
        let e = try entry()
        let r = try XCTUnwrap(PulseWaveformComparison.records([e]).first)
        XCTAssertEqual(r.trace, e.trace)
        XCTAssertGreaterThanOrEqual(PulseWaveformComparison.cycles(r).count, 5)
        XCTAssertTrue(PulseWaveformComparison.records([try entry(complete: false)]).isEmpty)
        XCTAssertTrue(PulseWaveformComparison.records([e,e]).isEmpty)
    }
    func testPhaseComparisonNeverAddsSamplePoints() throws {
        let e = try entry(fps: 100)
        let r = try XCTUnwrap(PulseWaveformComparison.records([e]).first)
        let cycles = PulseWaveformComparison.cycles(r)
        XCTAssertGreaterThanOrEqual(cycles.count, 5)
        for cycle in cycles {
            XCTAssertTrue(cycle.points.allSatisfy { point in r.trace.points.contains { abs($0.seconds - point.originalSeconds) < 0.000001 } })
            XCTAssertTrue(cycle.points.allSatisfy { (0...1).contains($0.phase) })
            XCTAssertEqual(cycle.points.map(\.height).max() ?? 0, 1, accuracy: 0.00001)
        }
    }
}
