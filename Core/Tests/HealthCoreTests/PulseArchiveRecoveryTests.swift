import XCTest
@testable import HealthCore

final class PulseArchiveRecoveryTests: XCTestCase {
    private func entry(_ start: Double, id: UUID = UUID()) -> PulseArchive.Entry {
        let date = Date(timeIntervalSince1970: start)
        return .init(id: id, optical: .init(rate: 72, start: date, end: date.addingTimeInterval(12),
            peakCount: 13, coefficientOfVariation: 0.04, channel: "red", coverage: 0.96), waveform: nil)
    }
    private func object<T: Encodable>(_ item: T) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as? [String: Any])
    }
    private func data(_ rows: [[String: Any]], groups: [[String: Any]] = []) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["schemaVersion": 1, "entries": rows, "precisionSeries": groups])
    }
    func testPreservesValidEntryWithoutRewritingInvalidRows() throws {
        let good = entry(100)
        var corrupt = try object(entry(200))
        var optical = try XCTUnwrap(corrupt["optical"] as? [String: Any])
        optical["rate"] = 0; corrupt["optical"] = optical
        let bytes = try data([try object(good), corrupt])
        let preview = try PulseArchiveRecovery.preview(bytes)
        XCTAssertEqual(preview.totalEntries, 2)
        XCTAssertEqual(preview.recoveredEntries, 1)
        XCTAssertEqual(preview.candidate.entries, [good])
        XCTAssertTrue(preview.candidate.isValid)
        XCTAssertEqual(try PulseArchiveRecovery.preview(bytes), preview)
    }
    func testDuplicateIDsAndWindowsAreExcluded() throws {
        let first = entry(100), good = entry(300)
        let bytes = try data([try object(first), try object(entry(200, id: first.id)), try object(good)])
        XCTAssertEqual(try PulseArchiveRecovery.preview(bytes).candidate.entries, [good])
        let duplicateWindow = try data([try object(first), try object(entry(100)), try object(good)])
        XCTAssertEqual(try PulseArchiveRecovery.preview(duplicateWindow).candidate.entries, [good])
    }
    func testUnknownVersionAndNoValidRowsNeverProduceEmptyReplacement() throws {
        XCTAssertThrowsError(try PulseArchiveRecovery.preview(Data(#"{"schemaVersion":2,"entries":[]}"#.utf8)))
        XCTAssertThrowsError(try PulseArchiveRecovery.preview(try data([])))
        XCTAssertThrowsError(try PulseArchiveRecovery.preview(Data("not JSON".utf8)))
    }
}
