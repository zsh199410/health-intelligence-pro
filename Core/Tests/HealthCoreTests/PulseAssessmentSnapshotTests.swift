import XCTest
@testable import HealthCore

final class PulseAssessmentSnapshotTests: XCTestCase {
    func testRejectedSnapshotImmutableAndRoundTrip() throws {
        let t = Date(timeIntervalSince1970: 100)
        let input = try XCTUnwrap(PulseAssessment(precision: false, outcome: .rejected, rounds: [], date: t, reason: "拒测"))
        let snapshot = try XCTUnwrap(PulseAssessmentSnapshot(assessment: input, savedAt: t, text: "本次无有效脉率"))
        XCTAssertNil(snapshot.rate)
        XCTAssertNil(PulseAssessmentSnapshot(assessment: input, savedAt: t.addingTimeInterval(-1), text: "报告"))
        var archive = PulseAssessmentSnapshotArchive()
        XCTAssertTrue(archive.save(snapshot))
        XCTAssertTrue(archive.save(snapshot))
        let changed = try XCTUnwrap(PulseAssessmentSnapshot(assessment: input, savedAt: t, text: "其他报告"))
        XCTAssertFalse(archive.save(changed))
        XCTAssertEqual(archive.records, [snapshot])
        let decoded = try JSONDecoder().decode(PulseAssessmentSnapshotArchive.self, from: JSONEncoder().encode(archive))
        XCTAssertEqual(decoded, archive)
        XCTAssertTrue(decoded.isValid)
        archive.remove(snapshot.id)
        XCTAssertTrue(archive.records.isEmpty)
    }
    func testWaveformSnapshotRoundTripAndLegacyCompatibility() throws {
        let t = Date(timeIntervalSince1970: 100)
        let round = PulseMeasurementSession.Optical(rate: 75, start: t, end: t.addingTimeInterval(12),
            peakCount: 14, coefficientOfVariation: 0.05, channel: "red", coverage: 0.95)
        let input = try XCTUnwrap(PulseAssessment(precision: false, outcome: .accepted, rounds: [round], date: round.end))
        let trace = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: [
            .init(seconds: 0, intensity: 0.7), .init(seconds: 12, intensity: 0.69)]))
        let snapshot = try XCTUnwrap(PulseAssessmentSnapshot(assessment: input, savedAt: round.end, text: "真实波形", traces: [trace]))
        let restored = try JSONDecoder().decode(PulseAssessmentSnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(restored, snapshot)
        XCTAssertTrue(restored.isValid)
        XCTAssertEqual(try XCTUnwrap(try XCTUnwrap(restored.traces).first ?? nil).segments.count, 2)
        XCTAssertNil(PulseAssessmentSnapshot(assessment: input, savedAt: round.end, text: "错误数量", traces: []))
        let wrong = try XCTUnwrap(PulseArchive.Trace(channel: "green", points: trace.points))
        XCTAssertNil(PulseAssessmentSnapshot(assessment: input, savedAt: round.end, text: "错误通道", traces: [wrong]))
        let short = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: [.init(seconds: 0, intensity: 0.7), .init(seconds: 2, intensity: 0.69)]))
        XCTAssertNil(PulseAssessmentSnapshot(assessment: input, savedAt: round.end, text: "错误时长", traces: [short]))
        let legacy = try XCTUnwrap(PulseAssessmentSnapshot(assessment: input, savedAt: round.end, text: "旧版"))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as? [String: Any])
        json.removeValue(forKey: "traces")
        let decoded = try JSONDecoder().decode(PulseAssessmentSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(decoded.traces)
        XCTAssertTrue(decoded.isValid)
    }

    func testSnapshotKeepsExactQuestionnaireAndRejectsFutureSurvey() throws {
        let t = Date(timeIntervalSince1970: 100)
        let input = try XCTUnwrap(PulseAssessment(precision: false, outcome: .rejected, rounds: [], date: t))
        let values = Dictionary(uniqueKeysWithValues: ConstitutionQuestionnaire.questions(applicable: .a6item3).map { ($0.id, 1) })
        let answers = try XCTUnwrap(ConstitutionQuestionnaire.answers(values, applicable: .a6item3))
        let survey = try XCTUnwrap(ConstitutionStandardScore.Record(date: t, applicableItem: .a6item3, answers: answers))
        let snapshot = try XCTUnwrap(PulseAssessmentSnapshot(assessment: input, savedAt: t, text: "问卷独立来源", constitution: survey))
        XCTAssertTrue(snapshot.isValid)
        let restored = try JSONDecoder().decode(PulseAssessmentSnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(restored.constitution, survey)
        let future = try XCTUnwrap(ConstitutionStandardScore.Record(date: t.addingTimeInterval(1), applicableItem: .a6item3, answers: answers))
        XCTAssertNil(PulseAssessmentSnapshot(assessment: input, savedAt: t, text: "未来问卷", constitution: future))
    }

    func testLegacyEmbeddedQuestionnaireDoesNotBlockHistoryOrBecomeVerified() throws {
        let date = Date(timeIntervalSince1970: 100)
        let input = try XCTUnwrap(PulseAssessment(precision: false, outcome: .rejected, rounds: [], date: date))
        let values = Dictionary(uniqueKeysWithValues: ConstitutionQuestionnaire.questions(applicable: .a6item3).map { ($0.id, 1) })
        let answers = try XCTUnwrap(ConstitutionQuestionnaire.answers(values, applicable: .a6item3))
        let survey = try XCTUnwrap(ConstitutionStandardScore.Record(date: date, applicableItem: .a6item3, answers: answers))
        let snapshot = try XCTUnwrap(PulseAssessmentSnapshot(assessment: input, savedAt: date, text: "历史问卷原文", constitution: survey))
        var archive = PulseAssessmentSnapshotArchive()
        XCTAssertTrue(archive.save(snapshot))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(archive)) as? [String: Any])
        var records = try XCTUnwrap(json["records"] as? [[String: Any]])
        var embedded = try XCTUnwrap(records[0]["constitution"] as? [String: Any])
        embedded.removeValue(forKey: "questionnaireRevision")
        records[0]["constitution"] = embedded
        json["records"] = records
        var restored = try JSONDecoder().decode(PulseAssessmentSnapshotArchive.self, from: JSONSerialization.data(withJSONObject: json))
        let old = try XCTUnwrap(restored.records.first)
        XCTAssertTrue(restored.isValid)
        XCTAssertNil(old.verifiedConstitution)
        XCTAssertTrue(old.hasUnverifiedConstitution)
        XCTAssertEqual(old.text, "历史问卷原文")
        XCTAssertTrue(old.exportText.contains("未按当前题目版本核验"))
        XCTAssertTrue(old.exportText.hasSuffix(old.text))
        XCTAssertFalse(PulseAssessmentSnapshotArchive().records.contains(old))
        var newArchive = PulseAssessmentSnapshotArchive()
        XCTAssertFalse(newArchive.save(old))
        let nextInput = try XCTUnwrap(PulseAssessment(precision: false, outcome: .stopped, rounds: [], date: date))
        let next = try XCTUnwrap(PulseAssessmentSnapshot(assessment: nextInput, savedAt: date, text: "新报告"))
        XCTAssertTrue(restored.save(next))
        XCTAssertEqual(restored.records.count, 2)
        restored.remove(old.id)
        XCTAssertEqual(restored.records, [next])
    }
    func testCurrentRevisionCorruptionStillRejectedAndTextOnlyLegacyWarned() throws {
        let date = Date(timeIntervalSince1970: 100)
        let input = try XCTUnwrap(PulseAssessment(precision: false, outcome: .rejected, rounds: [], date: date))
        let values = Dictionary(uniqueKeysWithValues: ConstitutionQuestionnaire.questions(applicable: .a6item3).map { ($0.id, 1) })
        let answers = try XCTUnwrap(ConstitutionQuestionnaire.answers(values, applicable: .a6item3))
        let survey = try XCTUnwrap(ConstitutionStandardScore.Record(date: date, applicableItem: .a6item3, answers: answers))
        let snapshot = try XCTUnwrap(PulseAssessmentSnapshot(assessment: input, savedAt: date, text: "当前问卷", constitution: survey))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot)) as? [String: Any])
        var embedded = try XCTUnwrap(json["constitution"] as? [String: Any])
        var results = try XCTUnwrap(embedded["results"] as? [[String: Any]])
        results[0]["score"] = 101
        embedded["results"] = results
        json["constitution"] = embedded
        let invalid = try JSONDecoder().decode(PulseAssessmentSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertFalse(invalid.isValid)
        let textOnly = try XCTUnwrap(PulseAssessmentSnapshot(assessment: input, savedAt: date, text: "GB/T 46939-2025 旧报告"))
        XCTAssertTrue(textOnly.isValid)
        XCTAssertTrue(textOnly.hasUnverifiedConstitution)
        XCTAssertNotNil(textOnly.constitutionHistoryNotice)
    }
}
