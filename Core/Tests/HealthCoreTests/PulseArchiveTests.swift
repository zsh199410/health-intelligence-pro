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
}
