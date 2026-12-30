import XCTest
@testable import HealthCore

final class PulseWatchDifferenceHistoryTests: XCTestCase {
    func testHistoryLineNeedsTwoPairs() {
        XCTAssertNil(BodyPanorama.watchDifferenceHistoryLine(samples: []))
        XCTAssertNil(BodyPanorama.watchDifferenceHistoryLine(
            samples: [(pulseRate: 72, watchRate: 70)]))
    }

    func testHistoryLineAverages() {
        let line = BodyPanorama.watchDifferenceHistoryLine(samples: [
            (pulseRate: 74, watchRate: 70),
            (pulseRate: 72, watchRate: 70),
            (pulseRate: 73, watchRate: 70)
        ])
        XCTAssertNotNil(line)
        XCTAssertTrue(line!.contains("近 3 次"))
        XCTAssertTrue(line!.contains("把脉平均比手表高 3 次/分"))
        XCTAssertTrue(line!.contains("只作参考"))
    }

    func testHistoryLineCapsAtLimitAndDropsInvalid() {
        var samples: [(pulseRate: Double, watchRate: Double)] =
            (0..<15).map { _ in (pulseRate: 70, watchRate: 70) }
        samples.append((pulseRate: .nan, watchRate: 70))
        let line = BodyPanorama.watchDifferenceHistoryLine(samples: samples)
        XCTAssertTrue(line!.contains("近 10 次"))
        XCTAssertTrue(line!.contains("平均基本一致"))
    }

    func testAttachWatchRateFirstValueWins() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let optical = PulseMeasurementSession.Optical(
            rate: 72, start: start, end: start.addingTimeInterval(12),
            peakCount: 14, coefficientOfVariation: 0.04,
            channel: "green", coverage: 1)
        var archive = PulseArchive()
        XCTAssertTrue(archive.upsertCapture(optical, waveform: nil))
        XCTAssertTrue(archive.attachWatchRate(optical, watchRate: 70))
        XCTAssertFalse(archive.attachWatchRate(optical, watchRate: 90))
        XCTAssertEqual(archive.entries.first?.watchRate, 70)
        XCTAssertTrue(archive.isValid)
    }

    func testLegacyArchiveWithoutWatchRateDecodes() throws {
        let json = """
        {"schemaVersion":1,"entries":[{"id":"11111111-1111-1111-1111-111111111111",        "optical":{"rate":72,"start":0,"end":12,"peakCount":14,        "coefficientOfVariation":0.04,"channel":"green","coverage":1}}]}
        """
        let archive = try JSONDecoder().decode(
            PulseArchive.self, from: Data(json.utf8))
        XCTAssertNil(archive.entries.first?.watchRate)
    }
}
