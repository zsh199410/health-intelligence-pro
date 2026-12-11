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
}
