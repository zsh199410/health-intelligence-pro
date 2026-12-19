import XCTest
@testable import HealthCore

final class PulseHistoryComparisonTests: XCTestCase {
    private let t = Date(timeIntervalSince1970: 1800000000)
    private func optical(_ rate: Double, offset: Double = 0, hand: PulseMeasurementSession.MeasurementHand? = .left, duration: Double = 12) -> PulseMeasurementSession.Optical {
        .init(rate: rate, start: t.addingTimeInterval(offset), end: t.addingTimeInterval(offset + duration), peakCount: 12,
              coefficientOfVariation: 0.03, channel: "red", coverage: 0.98, hand: hand)
    }
    private func assessment(_ o: PulseMeasurementSession.Optical) -> PulseAssessment {
        PulseAssessment(precision: false, outcome: .accepted, rounds: [o], date: o.end.addingTimeInterval(1))!
    }
    func testHistoryUsesDistinctDayMediansAndDoesNotCountReplicatesAsDays() throws {
        let prior = (1...3).map { day in PulseArchive.Entry(optical: optical(58 + Double(day)*2, offset: -Double(day)*86400), waveform: nil) }
        let comparison = try XCTUnwrap(PulseHistoryComparison.compare(assessment(optical(70)), entries: prior))
        XCTAssertEqual(comparison.days, 3)
        XCTAssertEqual(comparison.medianRate, 62)
        XCTAssertEqual(comparison.difference, 8)
        XCTAssertEqual(Set(comparison.priorIDs), Set(prior.map(\.id)))
        XCTAssertNil(PulseHistoryComparison.compare(assessment(optical(70)), entries: Array(prior.prefix(2))))
    }
    func testDifferentHandsDurationsOverlapAndDuplicateIdentityRefuseHistory() {
        let prior = (1...3).map { day in PulseArchive.Entry(optical: optical(60, offset: -Double(day)*86400), waveform: nil) }
        XCTAssertNil(PulseHistoryComparison.compare(assessment(optical(70, hand: .right)), entries: prior))
        XCTAssertNil(PulseHistoryComparison.compare(assessment(optical(70, hand: nil)), entries: prior))
        XCTAssertNil(PulseHistoryComparison.compare(assessment(optical(70, duration: 30)), entries: prior))
        XCTAssertNil(PulseHistoryComparison.compare(assessment(optical(70)), entries: prior + [prior[0]]))
        let duplicates = prior.map { PulseArchive.Entry(optical: $0.optical, waveform: nil) }
        XCTAssertNil(PulseHistoryComparison.compare(assessment(optical(70)), entries: prior + duplicates))
        let overlapping = PulseArchive.Entry(optical: optical(60, offset: -86400 + 5), waveform: nil)
        XCTAssertNil(PulseHistoryComparison.compare(assessment(optical(70)), entries: prior + [overlapping]))
    }
    func testSnapshotDifferencesNeverUseFailedRatesOrMissingHand() throws {
        let old = try XCTUnwrap(PulseAssessmentSnapshot(assessment: assessment(optical(60, offset: -86400)), savedAt: t, text: "旧报告"))
        let current = try XCTUnwrap(PulseAssessmentSnapshot(assessment: assessment(optical(70)), savedAt: t.addingTimeInterval(20), text: "本次报告"))
        XCTAssertEqual(PulseHistoryComparison.snapshotRateDifference(current: current, previous: old), 10)
        let failed = try XCTUnwrap(PulseAssessment(precision: false, outcome: .rejected, rounds: [], date: t.addingTimeInterval(30)))
        let snapshot = try XCTUnwrap(PulseAssessmentSnapshot(assessment: failed, savedAt: failed.date, text: "失败报告"))
        XCTAssertNil(PulseHistoryComparison.snapshotRateDifference(current: snapshot, previous: old))
        XCTAssertNil(PulseHistoryComparison.snapshotRateDifference(current: old, previous: current))
    }
    func testQuestionnaireChangeUsesVerifiedVersionsAndKeepsAllNineOutcomes() throws {
        let q = ConstitutionQuestionnaire.questions(applicable: .a6item3)
        var values = Dictionary(uniqueKeysWithValues: q.map { ($0.id, 1) }); values["energy"] = 5
        let old = try XCTUnwrap(ConstitutionStandardScore.Record(date: t.addingTimeInterval(-86400), applicableItem: .a6item3, answers: try XCTUnwrap(ConstitutionQuestionnaire.answers(values, applicable: .a6item3))))
        values["energy"] = 1
        let current = try XCTUnwrap(ConstitutionStandardScore.Record(date: t, applicableItem: .a6item3, answers: try XCTUnwrap(ConstitutionQuestionnaire.answers(values, applicable: .a6item3))))
        let changes = PulseHistoryComparison.constitutionChanges(current: current, previous: old)
        XCTAssertEqual(changes.count, 9)
        XCTAssertEqual(changes.first?.before, 100)
        XCTAssertEqual(changes.first?.after, 75)
        XCTAssertTrue(PulseHistoryComparison.constitutionChanges(current: current, previous: current).isEmpty)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any]); json.removeValue(forKey: "questionnaireRevision")
        let legacy = try JSONDecoder().decode(ConstitutionStandardScore.Record.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertTrue(PulseHistoryComparison.constitutionChanges(current: current, previous: legacy).isEmpty)
    }
}
