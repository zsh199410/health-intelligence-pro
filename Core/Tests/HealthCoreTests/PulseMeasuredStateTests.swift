import XCTest
@testable import HealthCore

final class PulseMeasuredStateTests: XCTestCase {
    private let t = Date(timeIntervalSince1970: 1800000000)
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c
    }
    private func point(_ days: Double, _ value: Double, source: String = "Watch", id: UUID = UUID()) -> PulseHealthTrend.Point {
        let date = t.addingTimeInterval(days * 86400)
        return .init(id: id, start: date, end: date, value: value, source: source)
    }
    func testDailyMedianAndNoQuestionnaireDependency() throws {
        let current = point(0, 50)
        let prior = (1...7).map { point(-Double($0), 40) } + (0..<20).map { _ in point(-1, 80) }
        let c = try XCTUnwrap(PulseMeasuredState.compare(metric: .hrv, current: current, prior: prior, through: t, calendar: calendar))
        XCTAssertEqual(c.days, 7); XCTAssertEqual(c.median, 40); XCTAssertEqual(c.difference, 10)
        XCTAssertTrue(c.textLines.last?.contains("不生成压力或恢复评分") == true)
    }
    func testRejectsStaleFutureInvalidAndInsufficientSameSource() {
        let prior = (1...7).map { point(-Double($0), 96, source: "Other") }
        XCTAssertNil(PulseMeasuredState.compare(metric: .oxygen, current: point(0, 98), prior: prior, through: t, calendar: calendar))
        let valid = (1...7).map { point(-Double($0), 96) }
        for invalid in [point(0, 101), point(-2, 98), point(1, 98)] {
            XCTAssertNil(PulseMeasuredState.compare(metric: .oxygen, current: invalid, prior: valid, through: t, calendar: calendar))
        }
        XCTAssertNil(PulseMeasuredState.compare(metric: .oxygen, current: point(0, 98), prior: Array(valid.prefix(6)), through: t, calendar: calendar))
    }
    func testConflictingIDsNeverCountAndOxygenUsesPercentagePoints() throws {
        let prior = (1...7).map { point(-Double($0), 96) }
        let first = try XCTUnwrap(prior.first)
        let conflict = PulseHealthTrend.Point(id: first.id, start: first.start, end: first.end, value: 99, source: first.source)
        XCTAssertNil(PulseMeasuredState.compare(metric: .oxygen, current: point(0, 98), prior: prior + [conflict], through: t, calendar: calendar))
        let result = try XCTUnwrap(PulseMeasuredState.compare(metric: .oxygen, current: point(0, 98), prior: prior + [first], through: t, calendar: calendar))
        XCTAssertEqual(result.difference, 2); XCTAssertTrue(result.textLines[0].contains("百分点"))
    }
}
