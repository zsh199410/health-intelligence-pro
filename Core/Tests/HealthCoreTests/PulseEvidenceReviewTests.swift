import XCTest
@testable import HealthCore

final class PulseEvidenceReviewTests: XCTestCase {
    private let t = Date(timeIntervalSince1970: 1800000000)
    private func optical() -> PulseMeasurementSession.Optical {
        .init(rate: 60, start: t, end: t.addingTimeInterval(12), peakCount: 12,
              coefficientOfVariation: 0.02, channel: "red", coverage: 0.98, hand: .left)
    }
    private func assessment() -> PulseAssessment {
        PulseAssessment(precision: false, outcome: .accepted, rounds: [optical()], date: t.addingTimeInterval(13))!
    }
    func testQualityCapabilitiesDoNotPromoteRateToMorphologyOrPressure() throws {
        let trace = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: (0...360).map { i in
            .init(seconds: Double(i)/30, intensity: 0.7 + 0.01*sin(Double(i)/30 * 2 * .pi))
        }))
        let entry = PulseArchive.Entry(optical: optical(), waveform: nil, trace: trace)
        let evidence = PulseAssessmentEvidence(round: optical(), entries: [entry])
        let availability = PulseSignalAvailability(evidence)
        XCTAssertEqual(availability.sampleRateHz, 30)
        XCTAssertTrue(availability.textLines[0].contains("30.00 Hz"))
        XCTAssertTrue(availability.textLines[0].contains("33.33 ms"))
        XCTAssertEqual(availability.capabilities.first { $0.id == "rate" }?.state, .available)
        XCTAssertEqual(availability.capabilities.first { $0.id == "raw" }?.state, .available)
        XCTAssertEqual(availability.capabilities.first { $0.id == "geometry" }?.state, .unavailable)
        XCTAssertEqual(availability.capabilities.first { $0.id == "pressure" }?.state, .unavailable)
        XCTAssertEqual(availability.capabilities.first { $0.id == "notch" }?.state, .unavailable)
        XCTAssertEqual(PulseSignalAvailability(PulseAssessmentEvidence(round: optical(), entries: [])).capabilities.first?.state, .limited)
    }
    func testDifferentSourcesAndFutureObservationsNeverBecomeWatchEvidence() throws {
        XCTAssertEqual(PulseEvidenceReview.healthSource(deviceModel: "iPhone", manufacturer: "Apple Inc.", manuallyEntered: false), .healthKit)
        XCTAssertEqual(PulseEvidenceReview.healthSource(deviceModel: nil, manufacturer: "Apple Inc.", manuallyEntered: false), .healthKit)
        XCTAssertEqual(PulseEvidenceReview.healthSource(deviceModel: "Watch", manufacturer: "Other", manuallyEntered: false), .healthKit)
        XCTAssertEqual(PulseEvidenceReview.healthSource(deviceModel: "Watch", manufacturer: "Apple Inc.", manuallyEntered: true), .healthKit)
        XCTAssertEqual(PulseEvidenceReview.healthSource(deviceModel: "Watch", manufacturer: "Apple Inc.", manuallyEntered: false), .watch)
        let a = assessment()
        let valid = PulseEvidenceReview.HealthObservation(id: UUID(), name: "心率", value: "60 次/分", source: .healthKit, sourceLabel: "外部设备", start: t, end: t.addingTimeInterval(10))
        let future = PulseEvidenceReview.HealthObservation(id: UUID(), name: "心率", value: "60", source: .watch, sourceLabel: "Watch", start: t, end: t.addingTimeInterval(20))
        let fake = PulseEvidenceReview.HealthObservation(id: UUID(), name: "转录", value: "60", source: .professional, sourceLabel: "不属于传感器", start: t, end: t)
        let findings = PulseEvidenceReview.findings(assessment: a, evidence: [], history: [], constitution: nil, constitutionHistory: [], health: [valid, future, fake], fourExam: [], palpations: [], through: a.date)
        let health = findings.filter { $0.id.hasPrefix("health-") }
        XCTAssertEqual(health.count, 1)
        XCTAssertEqual(health.first?.source, .healthKit)
        XCTAssertEqual(health.first?.evidenceIDs, [valid.id])
        XCTAssertTrue(health.first?.boundary.contains("不等于逐搏配对") == true)
    }
    func testExplicitFourExamReferencesPreserveProfessionalProvenanceAndMissingLinks() throws {
        let a = assessment(), entry = PulseArchive.Entry(optical: optical(), waveform: nil)
        let evidence = PulseAssessmentEvidence(round: optical(), entries: [entry])
        let record = try XCTUnwrap(PulseTraditionalRecord.FourExam(date: a.date, observer: .clinicianReport, notes: [.inquiry: "原始主诉"], opticalRecordID: entry.id, palpationRecordID: UUID(), professionalConclusion: "医生原文"))
        let unrelated = try XCTUnwrap(PulseTraditionalRecord.FourExam(date: a.date, observer: .selfObservation, notes: [.inquiry: "其他记录"], opticalRecordID: UUID(), palpationRecordID: nil))
        let findings = PulseEvidenceReview.findings(assessment: a, evidence: [evidence], history: [], constitution: nil, constitutionHistory: [], health: [], fourExam: [record, unrelated], palpations: [], through: a.date)
        let linked = findings.filter { $0.id.hasPrefix("four-") }
        XCTAssertEqual(linked.count, 1)
        XCTAssertEqual(linked.first?.source, .professional)
        XCTAssertEqual(linked.first?.evidenceIDs, [record.id, entry.id])
        XCTAssertTrue(linked.first?.detail.contains("关联切诊缺失") == true)
        XCTAssertTrue(linked.first?.boundary.contains("不转成自动诊断") == true)
    }
    func testRejectedAttemptHasNoOpticalOrHistoricalSubstitution() throws {
        let failed = try XCTUnwrap(PulseAssessment(precision: false, outcome: .rejected, rounds: [], date: t))
        let entry = PulseArchive.Entry(optical: optical(), waveform: nil)
        let findings = PulseEvidenceReview.findings(assessment: failed, evidence: [PulseAssessmentEvidence(round: optical(), entries: [entry])], history: [entry], constitution: nil, constitutionHistory: [], health: [], fourExam: [], palpations: [], through: t)
        XCTAssertTrue(findings.isEmpty)
    }
    func testCursorReturnsOnlyActualPointsAndNeverBridgesBreaks() throws {
        let trace = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: [0, 0.1, 0.5, 0.6].map { .init(seconds: $0, intensity: 0.7) }))
        XCTAssertEqual(PulseWaveformCursor.sample(in: trace, at: 0.08), trace.points[1])
        XCTAssertNil(PulseWaveformCursor.sample(in: trace, at: 0.3))
        XCTAssertNil(PulseWaveformCursor.sample(in: trace, at: .nan))
        XCTAssertNil(PulseWaveformCursor.sample(in: trace, at: 0.7))
    }
}
