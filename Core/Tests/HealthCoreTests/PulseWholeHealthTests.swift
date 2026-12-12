import XCTest
@testable import HealthCore

final class PulseWholeHealthTests: XCTestCase {
    func testAllElevenTraditionalConcepts() {
        XCTAssertEqual(PulseOrganKnowledge.entries.filter { $0.group == .zang }.count, 5)
        XCTAssertEqual(PulseOrganKnowledge.entries.filter { $0.group == .fu }.count, 6)
        XCTAssertEqual(Set(PulseOrganKnowledge.entries.map(\.id)).count, 11)
        XCTAssertEqual(PulseOrganKnowledge.search("三焦").map(\.name), ["三焦"])
    }
    func testDiaryDoesNotFillUnansweredDomains() throws {
        XCTAssertNil(PulseWellnessDiary.Entry(date: Date(), responses: [:], note: ""))
        let entry = try XCTUnwrap(PulseWellnessDiary.Entry(date: Date(), responses: [.sleep: .noticeable], note: "自述"))
        XCTAssertEqual(entry.responses.count, 1)
        XCTAssertNil(entry.responses[.breathing])
        XCTAssertEqual(try JSONDecoder().decode(PulseWellnessDiary.Entry.self, from: JSONEncoder().encode(entry)), entry)
    }
}
