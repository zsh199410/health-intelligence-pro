import XCTest
@testable import HealthCore

final class PulseConstitutionResearchFeaturesTests: XCTestCase {
    private let t = Date(timeIntervalSince1970: 1000)
    func testActualFeaturesWithoutQuestionnaireOrInventedMorphology() throws {
        let round = PulseMeasurementSession.Optical(rate: 75, start: t, end: t.addingTimeInterval(12),
            peakCount: 14, coefficientOfVariation: 0.04, channel: "red", coverage: 0.97, hand: .left)
        let a = try XCTUnwrap(PulseAssessment(precision: false, outcome: .accepted, rounds: [round], date: round.end))
        let trace = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: (0...360).map {
            .init(seconds: Double($0)/30, intensity: 0.7 + 0.01*sin(Double($0)/30 * 2 * .pi * 1.25))
        }))
        let intervals = try XCTUnwrap(PulseSignalFeatures(intervalsSeconds: Array(repeating: 0.8, count: 10)))
        let entry = PulseArchive.Entry(optical: round, waveform: nil, trace: trace, signalFeatures: intervals)
        let vector = try XCTUnwrap(PulseConstitutionResearchFeatures.extract(a, entries: [entry]))
        XCTAssertEqual(vector.rounds.first?.recordID, entry.id)
        XCTAssertEqual(vector.rounds.first?.sampleRateHz, 30)
        XCTAssertEqual(vector.rounds.first?.intervalMedianMilliseconds, 800)
        XCTAssertNotNil(vector.rounds.first?.shape)
        XCTAssertEqual(try JSONDecoder().decode(PulseConstitutionResearchFeatures.Vector.self, from: JSONEncoder().encode(vector)), vector)
        XCTAssertNil(PulseConstitutionResearchFeatures.extract(a, entries: []))
        XCTAssertNil(PulseConstitutionResearchFeatures.extract(a, entries: [entry, entry]))
        XCTAssertNil(PulseConstitutionResearchFeatures.extract(a, entries: [.init(optical: round, waveform: nil, trace: trace)]))
        let failed = try XCTUnwrap(PulseAssessment(precision: false, outcome: .rejected, rounds: [], date: t))
        XCTAssertNil(PulseConstitutionResearchFeatures.extract(failed, entries: [entry]))
    }
}
