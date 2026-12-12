import XCTest
@testable import HealthCore

final class PulseWaveformRepeatabilityTests: XCTestCase {
    private func entry(offset: Double, rise: Double, fps: Int = 100, channel: String = "red") -> PulseArchive.Entry {
        let t = Date(timeIntervalSince1970: 1800000000 + offset)
        let trace = PulseArchive.Trace(channel: channel, points: (0...12*fps).map { i in
            let time = Double(i) / Double(fps), phase = time - floor(time)
            let triangle = phase < rise ? phase / rise : (1 - phase) / (1 - rise)
            return .init(seconds: time, intensity: 0.7 - triangle*0.02)
        })!
        let optical = PulseMeasurementSession.Optical(rate: 60, start: t, end: t.addingTimeInterval(12), peakCount: 12,
            coefficientOfVariation: 0, channel: channel, coverage: 1, hand: .left)
        return .init(optical: optical, waveform: nil, trace: trace)
    }
    func testKnownShapeDifferenceUsesGatedActualGeometry() {
        let entries = [entry(offset: 0, rise: 0.3), entry(offset: 30, rise: 0.4)]
        guard case .available(let result) = PulseWaveformRepeatability.analyze(entries) else { return XCTFail("Expected actual triangle geometry") }
        XCTAssertEqual(result.periodRangeMilliseconds, 0, accuracy: 0.01)
        XCTAssertEqual(result.riseFractionRange, 0.1, accuracy: 0.02)
        XCTAssertEqual(Set(result.recordIDs), Set(entries.map(\.id)))
        XCTAssertEqual(entries[0].trace?.points.count, 1201)
        guard case .unavailable = PulseWaveformRepeatability.analyze(entries, expectedRecordCount: 3) else {
            return XCTFail("A missing third round cannot be hidden by compactMap")
        }
    }
    func testBadRoundDifferentChannelOverlapAndDuplicateDoNotGetDropped() {
        let a = entry(offset: 0, rise: 0.3)
        let cases = [[a, entry(offset: 30, rise: 0.3, fps: 30)], [a, entry(offset: 30, rise: 0.3, channel: "green")],
                     [a, entry(offset: 5, rise: 0.3)], [a, a]]
        for records in cases {
            guard case .unavailable = PulseWaveformRepeatability.analyze(records) else { return XCTFail("Must retain and reject failed comparison") }
        }
    }
}
