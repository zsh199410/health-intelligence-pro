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
}
