import XCTest
@testable import HealthCore

final class ConstitutionStandardScoreTests: XCTestCase {
    private typealias C = ConstitutionStandardScore
    private func baseline() -> [C.Table: [Int]] {
        var answers = Dictionary(uniqueKeysWithValues: C.Table.allCases.map { ($0, Array(repeating: 1, count: $0.count)) })
        answers[.balanced] = [5, 1, 1, 1]
        return answers
    }
    func testReverseItemsAndBalancedResult() throws {
        let result = try XCTUnwrap(C.evaluate(baseline()))
        XCTAssertEqual(result.count, 9)
        XCTAssertEqual(result[0].raw, 20)
        XCTAssertEqual(result[0].score, 100)
        XCTAssertEqual(result[0].outcome, .yes)
    }
    func testTendencyAndMultipleTypes() throws {
        var answers = baseline()
        answers[.yin] = [2, 3, 2]
        let result = try XCTUnwrap(C.evaluate(answers))
        XCTAssertEqual(result.first { $0.table == .yin }?.outcome, .tendency)
        XCTAssertEqual(result[0].outcome, .mostly)
        answers[.yin] = [3, 3, 3]; answers[.stasis] = [3, 3, 3]
        let multiple = try XCTUnwrap(C.evaluate(answers))
        XCTAssertEqual(multiple[0].outcome, .no)
        XCTAssertEqual(multiple.filter { $0.table != .balanced && $0.outcome == .yes }.count, 2)
    }
    func testRejectIncompleteInconsistentAndOutOfRange() {
        var answers = baseline()
        answers[.balanced] = [5, 2, 1, 1]
        XCTAssertNil(C.evaluate(answers))
        answers = baseline(); answers[.special] = [1, 2, 3]
        XCTAssertNil(C.evaluate(answers))
        answers = baseline(); answers[.special] = [1, 2, 3, 6]
        XCTAssertNil(C.evaluate(answers))
    }
    func testVerifiedLatestAndMultipleQualifyingTypes() throws {
        let now = Date(timeIntervalSince1970: 1000)
        var answers = baseline()
        answers[.yin] = [3, 3, 3]; answers[.stasis] = [3, 3, 3]
        let old = try XCTUnwrap(C.Record(date: now.addingTimeInterval(-10), applicableItem: .a6item3, answers: baseline()))
        let current = try XCTUnwrap(C.Record(date: now, applicableItem: .a6item4, answers: answers))
        let future = try XCTUnwrap(C.Record(date: now.addingTimeInterval(1), applicableItem: .a6item3, answers: baseline()))
        XCTAssertEqual(C.latestVerified([future, old, current], through: now), current)
        XCTAssertEqual(C.highlighted(current).map(\.table), [.yin, .stasis])
        XCTAssertNil(C.verified(future, through: now))
        XCTAssertEqual(C.highlighted(old).map(\.table), [.balanced])
    }
    func testTamperedCachedResultRejected() throws {
        let now = Date(timeIntervalSince1970: 1000)
        let record = try XCTUnwrap(C.Record(date: now, applicableItem: .a6item3, answers: baseline()))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        var rows = try XCTUnwrap(object["results"] as? [[String: Any]])
        rows[0]["score"] = 99
        object["results"] = rows
        let changed = try JSONDecoder().decode(C.Record.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(C.verified(changed, through: now))
    }
}
