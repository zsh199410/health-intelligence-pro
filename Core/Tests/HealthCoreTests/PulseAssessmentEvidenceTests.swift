import XCTest
@testable import HealthCore

final class PulseAssessmentEvidenceTests: XCTestCase {
    private let t = Date(timeIntervalSince1970: 100)
    private func round(offset: Double = 0, hand: PulseMeasurementSession.MeasurementHand = .left) -> PulseMeasurementSession.Optical {
        let d = t.addingTimeInterval(offset)
        return .init(rate: 75, start: d, end: d.addingTimeInterval(12), peakCount: 14, coefficientOfVariation: 0.05, channel: "red", coverage: 0.95, hand: hand)
    }
    func testExactMatchAndNoHistoricalSubstitution() throws {
        let o = round()
        let input = try XCTUnwrap(PulseAssessment(precision: false, outcome: .accepted, rounds: [o], date: t.addingTimeInterval(15)))
        let f = try XCTUnwrap(PulseSignalFeatures(intervalsSeconds: Array(repeating: 0.8, count: 8)))
        let trace = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: [.init(seconds: 0, intensity: 0.3), .init(seconds: 12, intensity: 0.31)]))
        let actual = PulseArchive.Entry(optical: o, waveform: nil, trace: trace, signalFeatures: f)
        let unrelated = PulseArchive.Entry(optical: round(offset: -40), waveform: nil, trace: trace)
        let evidence = try XCTUnwrap(PulseAssessmentEvidence.match(input, entries: [unrelated,actual]).first)
        XCTAssertEqual(evidence.recordID, actual.id)
        XCTAssertEqual(evidence.features, f)
        XCTAssertEqual(evidence.trace, trace)
        XCTAssertNil(PulseAssessmentEvidence.match(input, entries: [unrelated]).first?.recordID)
        XCTAssertNil(PulseAssessmentEvidence.match(input, entries: [actual,actual]).first?.recordID)
        let rejected = try XCTUnwrap(PulseAssessment(precision: false, outcome: .rejected, rounds: [], date: t))
        XCTAssertTrue(PulseAssessmentEvidence.match(rejected, entries: [actual]).isEmpty)
    }
    func testWrongHandAndInvalidWindowTraceRejected() throws {
        let o = round()
        let wrong = PulseArchive.Entry(optical: round(hand: .right), waveform: nil)
        XCTAssertNil(PulseAssessmentEvidence(round: o, entries: [wrong]).recordID)
        let trace = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: [.init(seconds: 0, intensity: 0.3), .init(seconds: 2, intensity: 0.31)]))
        let entry = PulseArchive.Entry(optical: o, waveform: nil, trace: trace)
        XCTAssertNil(PulseAssessmentEvidence(round: o, entries: [entry]).trace)
    }
}
