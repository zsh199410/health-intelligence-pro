import XCTest
@testable import HealthCore

final class ConstitutionObservationTests: XCTestCase {
    func testAllNineAndCompleteAnswersRequired() throws {
        XCTAssertEqual(ConstitutionObservation.Kind.allCases.count, 9)
        XCTAssertNil(ConstitutionObservation.Record(date: Date(), answers: [:]))
        let answers = Dictionary(uniqueKeysWithValues: ConstitutionObservation.Kind.allCases.map { ($0, ConstitutionObservation.Answer.unsure) })
        let record = try XCTUnwrap(ConstitutionObservation.Record(date: Date(), answers: answers))
        XCTAssertEqual(record.version, "observation-v1-not-GBT")
        XCTAssertEqual(try JSONDecoder().decode(ConstitutionObservation.Record.self, from: JSONEncoder().encode(record)), record)
    }
}
