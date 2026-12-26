import XCTest
@testable import HealthCore
final class ConstitutionQuestionnaireTests: XCTestCase {
    private typealias Q = ConstitutionQuestionnaire
    func testOfficialMappingAndRepeatedItems() throws {
        let questions = Q.questions(applicable: .a6item3)
        XCTAssertEqual(questions.count, 26)
        XCTAssertEqual(Set(questions.map(\.id)).count, 26)
        var values = Dictionary(uniqueKeysWithValues: questions.map { ($0.id, 1) })
        values["energy"] = 5; values["coldClothing"] = 3
        let answers = try XCTUnwrap(Q.answers(values, applicable: .a6item3))
        XCTAssertEqual(answers[.yang], [1, 3, 1])
        XCTAssertEqual(answers[.balanced], [5, 1, 1, 1])
        XCTAssertEqual(answers.values.reduce(0) { $0 + $1.count }, 29)
        XCTAssertNotNil(ConstitutionStandardScore.evaluate(answers))
        XCTAssertEqual(Q.mappings[.yin], ["bodyHeat", "drySkinLips", "cheekRed"])
        XCTAssertEqual(Q.mappings[.dampHeat], ["oilyFace", "urineHeat", "applicable"])
        XCTAssertEqual(Q.mappings[.stasis], ["pain", "darkFace", "darkLips"])
        XCTAssertTrue(questions.first { $0.id == "applicable" }?.text.contains("带下") == true)
        XCTAssertTrue(Q.questions(applicable: .a6item4).first { $0.id == "applicable" }?.text.contains("阴囊") == true)
    }
    func testIncompleteInvalidDraftAndLegacyAreNotRecertified() throws {
        XCTAssertNil(Q.answers([:], applicable: .a6item3))
        XCTAssertFalse(Q.Draft(values: ["unknown": 1]).isValid)
        XCTAssertFalse(Q.Draft(step: 26).isValid)
        XCTAssertFalse(Q.Draft(values: ["energy": 6]).isValid)
        let draft = Q.Draft(applicable: .a6item4, values: ["energy": 4], step: 3)
        XCTAssertEqual(try JSONDecoder().decode(Q.Draft.self, from: JSONEncoder().encode(draft)), draft)
        let values = Dictionary(uniqueKeysWithValues: Q.questions(applicable: .a6item4).map { ($0.id, 1) })
        let record = try XCTUnwrap(ConstitutionStandardScore.Record(date: Date(timeIntervalSince1970: 100), applicableItem: .a6item4, answers: try XCTUnwrap(Q.answers(values, applicable: .a6item4))))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        json.removeValue(forKey: "questionnaireRevision")
        let legacy = try JSONDecoder().decode(ConstitutionStandardScore.Record.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(ConstitutionStandardScore.verified(legacy, through: Date()))
        XCTAssertNotNil(ConstitutionStandardScore.verified(record, through: Date()))
        let history = ConstitutionStandardScore.partition([record, legacy], through: Date())
        XCTAssertEqual(history.verified, [record])
        XCTAssertEqual(history.unverified, [legacy])
    }
}
