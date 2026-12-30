import XCTest
@testable import HealthCore

final class PulseKnowledgeTests: XCTestCase {
    func testTwentyEightUniqueEntriesAndSearch() {
        XCTAssertEqual(PulseKnowledge.entries.count, 28)
        XCTAssertEqual(Set(PulseKnowledge.entries.map(\.id)).count, 28)
        XCTAssertEqual(PulseKnowledge.search("浮", category: .depth).map(\.name), ["浮"])
        XCTAssertTrue(PulseKnowledge.search("不存在的词").isEmpty)
        XCTAssertEqual(PulseKnowledge.search("", category: .rhythm).count, 3)
    }
}
