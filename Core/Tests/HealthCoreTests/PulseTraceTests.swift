import XCTest
@testable import HealthCore

final class PulseTraceTests: XCTestCase {
    func testTraceValidationAndGaps() throws {
        let points: [PulseArchive.Trace.Point] = [.init(seconds: 0, intensity: 0.4), .init(seconds: 0.03, intensity: 0.42), .init(seconds: 0.3, intensity: 0.41)]
        let trace = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: points))
        XCTAssertEqual(trace.segments.map(\.count), [2, 1])
        XCTAssertEqual(try JSONDecoder().decode(PulseArchive.Trace.self, from: JSONEncoder().encode(trace)), trace)
        XCTAssertNil(PulseArchive.Trace(channel: "red", points: [points[0], points[0]]))
        XCTAssertNil(PulseArchive.Trace(channel: "green", points: [points[0], .init(seconds: 1, intensity: .nan)]))
        XCTAssertNil(PulseArchive.Trace(channel: "unknown", points: points))
    }
    func testArchiveTraceRetainedAndDeleted() throws {
        let t = Date(timeIntervalSince1970: 100)
        let optical = PulseMeasurementSession.Optical(rate: 76, start: t, end: t.addingTimeInterval(12), peakCount: 13, coefficientOfVariation: 0.08, channel: "red", coverage: 0.95)
        let trace = try XCTUnwrap(PulseArchive.Trace(channel: "red", points: [.init(seconds: 0, intensity: 0.4), .init(seconds: 0.03, intensity: 0.42)]))
        var archive = PulseArchive()
        XCTAssertTrue(archive.upsertCapture(optical, waveform: nil, trace: trace))
        XCTAssertTrue(archive.upsertCapture(optical, waveform: nil))
        let restored = try JSONDecoder().decode(PulseArchive.self, from: JSONEncoder().encode(archive))
        XCTAssertEqual(restored.entries.first?.trace, trace)
        archive.remove(try XCTUnwrap(archive.entries.first?.id))
        XCTAssertTrue(archive.entries.isEmpty)
    }
}
