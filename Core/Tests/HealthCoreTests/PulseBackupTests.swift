import XCTest
@testable import HealthCore

final class PulseBackupTests: XCTestCase {
    private func snapshot(rate: Double, at t: Date, tendency: String) throws -> PulseAssessmentSnapshot {
        let round = PulseMeasurementSession.Optical(rate: rate, start: t, end: t.addingTimeInterval(12),
            peakCount: 14, coefficientOfVariation: 0.05, channel: "red", coverage: 0.95)
        let input = try XCTUnwrap(PulseAssessment(precision: false, outcome: .accepted, rounds: [round], date: round.end))
        return try XCTUnwrap(PulseAssessmentSnapshot(assessment: input, savedAt: round.end,
            text: "报告", tendencyPrimary: tendency, tendencyScore: 60))
    }

    func testBackupRoundTripAndMergeSkipsExisting() throws {
        let t = Date(timeIntervalSince1970: 1000)
        let existing = try snapshot(rate: 70, at: t, tendency: "平和质")
        let incoming = try snapshot(rate: 76, at: t.addingTimeInterval(3600), tendency: "气虚质")
        let backup = PulseBackup(exportedAt: t, archive: PulseArchive(),
                                 snapshots: [existing, incoming], constitutionRecords: [])
        XCTAssertTrue(backup.isValid)
        let decoded = try JSONDecoder().decode(PulseBackup.self, from: JSONEncoder().encode(backup))
        XCTAssertEqual(decoded, backup)

        let merged = try XCTUnwrap(decoded.merged(into: PulseArchive(),
                                                  snapshots: [existing],
                                                  constitutionRecords: []))
        XCTAssertEqual(merged.counts.snapshotsAdded, 1)
        XCTAssertEqual(merged.counts.skipped, 1)
        XCTAssertEqual(merged.snapshots.count, 2)
        // Re-importing the same backup adds nothing.
        let again = try XCTUnwrap(decoded.merged(into: merged.archive,
                                                 snapshots: merged.snapshots,
                                                 constitutionRecords: []))
        XCTAssertEqual(again.counts.snapshotsAdded, 0)
        XCTAssertEqual(again.snapshots.count, 2)
    }

    func testSnapshotTendencyLegacyCompatibility() throws {
        let t = Date(timeIntervalSince1970: 2000)
        let withTendency = try snapshot(rate: 72, at: t, tendency: "气郁质")
        XCTAssertEqual(withTendency.tendencyPrimary, "气郁质")
        XCTAssertTrue(withTendency.isValid)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(withTendency)) as? [String: Any])
        json.removeValue(forKey: "tendencyPrimary")
        json.removeValue(forKey: "tendencyScore")
        let legacy = try JSONDecoder().decode(PulseAssessmentSnapshot.self,
                                              from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(legacy.tendencyPrimary)
        XCTAssertTrue(legacy.isValid)
    }
}
