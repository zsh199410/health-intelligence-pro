import XCTest
@testable import HealthCore

final class PulseArchiveTests: XCTestCase {
    private func optical() -> PulseMeasurementSession.Optical {
        .init(rate: 76, start: Date(timeIntervalSince1970: 100), end: Date(timeIntervalSince1970: 112),
              peakCount: 13, coefficientOfVariation: 0.08, channel: "green", coverage: 0.95)
    }
    func testCaptureIsIdempotentAndRoundTrips() throws {
        var archive = PulseArchive()
        let wave = try XCTUnwrap(PulseArchive.WaveformSummary(frameCount: 360, duration: 12, minimum: 0.3, maximum: 0.4))
        archive.upsertCapture(optical(), waveform: wave)
        archive.upsertCapture(optical(), waveform: nil)
        XCTAssertEqual(archive.entries.count, 1)
        XCTAssertEqual(archive.entries.first?.waveform, wave)
        XCTAssertEqual(try JSONDecoder().decode(PulseArchive.self, from: JSONEncoder().encode(archive)), archive)
        archive.remove(try XCTUnwrap(archive.entries.first?.id))
        XCTAssertTrue(archive.entries.isEmpty)
    }
    func testRejectIncompleteSessionAndMalformedWave() {
        var archive = PulseArchive()
        XCTAssertFalse(archive.attachSession(.init(createdAt: Date()), ecgClassification: nil))
        XCTAssertNil(PulseArchive.WaveformSummary(frameCount: 2, duration: .nan, minimum: 0, maximum: 1))
        XCTAssertTrue(archive.entries.isEmpty)
    }
    func testInvalidCaptureCannotEnterArchive() {
        let t = Date()
        let bad = PulseMeasurementSession.Optical(rate: .nan, start: t, end: t.addingTimeInterval(12), peakCount: 13, coefficientOfVariation: 0.08, channel: "green", coverage: 0.95)
        var archive = PulseArchive()
        XCTAssertFalse(archive.upsertCapture(bad, waveform: nil))
        XCTAssertTrue(archive.entries.isEmpty)
    }
    func testDecodedArchiveRejectsDuplicateIdentityAndInvalidWave() throws {
        var archive = PulseArchive()
        let wave = try XCTUnwrap(PulseArchive.WaveformSummary(frameCount: 360, duration: 12, minimum: 0.3, maximum: 0.4))
        XCTAssertTrue(archive.upsertCapture(optical(), waveform: wave))
        XCTAssertTrue(archive.isValid)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(archive)) as? [String: Any])
        var entries = try XCTUnwrap(json["entries"] as? [[String: Any]])
        json["entries"] = entries + entries
        let duplicate = try JSONDecoder().decode(PulseArchive.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertFalse(duplicate.isValid)
        var summary = try XCTUnwrap(entries[0]["waveform"] as? [String: Any])
        summary["frameCount"] = 0
        entries[0]["waveform"] = summary
        json["entries"] = entries
        let corrupt = try JSONDecoder().decode(PulseArchive.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertFalse(corrupt.isValid)
    }
    func testDecodedInvalidIntervalCannotReachMedian() throws {
        let data = Data(#"{"intervalsSeconds":[]}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(PulseSignalFeatures.self, from: data))
        let valid = try XCTUnwrap(PulseSignalFeatures(intervalsSeconds: Array(repeating: 0.8, count: 8)))
        XCTAssertEqual(try JSONDecoder().decode(PulseSignalFeatures.self, from: JSONEncoder().encode(valid)), valid)
    }
    func testArchiveRejectsGroupWithMissingRound() throws {
        var archive = PulseArchive()
        var group = PulsePrecisionSeries()
        for start in [100.0, 145.0, 190.0] {
            let date = Date(timeIntervalSince1970: start)
            let round = PulseMeasurementSession.Optical(rate: 76, start: date, end: date.addingTimeInterval(30),
                peakCount: 36, coefficientOfVariation: 0.05, channel: "green", coverage: 0.95)
            XCTAssertEqual(group.append(round), .accepted)
            XCTAssertTrue(archive.upsertCapture(round, waveform: nil))
        }
        XCTAssertTrue(archive.upsertPrecisionSeries(group))
        XCTAssertTrue(archive.isValid)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(archive)) as? [String: Any])
        var entries = try XCTUnwrap(json["entries"] as? [[String: Any]])
        entries.removeLast()
        json["entries"] = entries
        let broken = try JSONDecoder().decode(PulseArchive.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertFalse(broken.isValid)
    }
}
