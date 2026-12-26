import XCTest
@testable import HealthCore

final class PulseHealthTrendTests: XCTestCase {
    func testChronologyFutureAndDeduplication() {
        let now = Date(timeIntervalSince1970: 1000)
        let cutoff = now.addingTimeInterval(-100)
        let a = PulseHealthTrend.Point(id: UUID(), start: cutoff, end: cutoff, value: 70, source: "Watch")
        let b = PulseHealthTrend.Point(id: UUID(), start: now, end: now, value: 70, source: "Other")
        let invalid = PulseHealthTrend.Point(id: UUID(), start: now, end: now.addingTimeInterval(1), value: 80, source: "Watch")
        let nan = PulseHealthTrend.Point(id: UUID(), start: now, end: now, value: .nan, source: "Watch")
        XCTAssertEqual(PulseHealthTrend.validated([b, invalid, a, nan, a], from: cutoff, through: now), [a, b])
    }
    func testSeparateSourcesNeverMerged() {
        let date = Date()
        let a = PulseHealthTrend.Point(id: UUID(), start: date, end: date, value: 70, source: "Watch")
        let b = PulseHealthTrend.Point(id: UUID(), start: date, end: date, value: 70, source: "Manual")
        XCTAssertEqual(PulseHealthTrend.validated([a,b], from: date, through: date).count, 2)
    }
}
