import XCTest
@testable import HealthCore

final class PulsePrecisionSeriesTests: XCTestCase {
    private func round(_ rate: Double, start: Double, duration: Double = 30) -> PulseMeasurementSession.Optical {
        let t = Date(timeIntervalSince1970: start)
        return .init(rate: rate, start: t, end: t.addingTimeInterval(duration), peakCount: 36, coefficientOfVariation: 0.05, channel: "green", coverage: 0.96)
    }
    func testCompleteConsistentMedianAndRoundTrip() throws {
        var series = PulsePrecisionSeries()
        XCTAssertEqual(series.append(round(76, start: 100)), .accepted)
        XCTAssertNil(series.median)
        XCTAssertEqual(series.append(round(78, start: 145)), .accepted)
        XCTAssertEqual(series.append(round(74, start: 190)), .accepted)
        XCTAssertEqual(series.spread, 4)
        XCTAssertEqual(series.median, 76)
        XCTAssertEqual(series.append(round(76, start: 235)), .complete)
        XCTAssertEqual(try JSONDecoder().decode(PulsePrecisionSeries.self, from: JSONEncoder().encode(series)), series)
    }
    func testDisagreementPreservesAllThreeWithoutMedian() {
        var series = PulsePrecisionSeries()
        for (rate, start) in [(76.0, 100.0), (91.0, 145.0), (77.0, 190.0)] {
            XCTAssertEqual(series.append(round(rate, start: start)), .accepted)
        }
        XCTAssertEqual(series.rounds.count, 3)
        XCTAssertEqual(series.spread, 15)
        XCTAssertNil(series.median)
    }
    func testDurationRestAndInvalidMetadata() {
        var series = PulsePrecisionSeries()
        XCTAssertEqual(series.append(round(76, start: 100, duration: 12)), .insufficientDuration)
        XCTAssertEqual(series.append(round(.nan, start: 100)), .invalid)
        XCTAssertEqual(series.append(round(76, start: 100)), .accepted)
        XCTAssertEqual(series.append(round(76, start: 144)), .insufficientRest)
        XCTAssertEqual(series.append(round(76, start: 100)), .insufficientRest)
        XCTAssertEqual(series.rounds.count, 1)
    }
    func testArchiveCompletedSeriesAndDeleteRound() throws {
        var archive = PulseArchive()
        var series = PulsePrecisionSeries()
        XCTAssertFalse(archive.upsertPrecisionSeries(series))
        for start in [100.0, 145.0, 190.0] {
            let value = round(76, start: start)
            XCTAssertEqual(series.append(value), .accepted)
            XCTAssertTrue(archive.upsertCapture(value, waveform: nil))
        }
        XCTAssertTrue(archive.upsertPrecisionSeries(series))
        XCTAssertTrue(archive.upsertPrecisionSeries(series))
        XCTAssertEqual(archive.completedPrecisionSeries.count, 1)
        let restored = try JSONDecoder().decode(PulseArchive.self, from: JSONEncoder().encode(archive))
        XCTAssertEqual(restored.completedPrecisionSeries, [series])
        archive.remove(try XCTUnwrap(archive.entries.first?.id))
        XCTAssertTrue(archive.completedPrecisionSeries.isEmpty)
    }
}
