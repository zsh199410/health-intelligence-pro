import XCTest
@testable import HealthCore

final class PulseTraditionalRecordTests: XCTestCase {
    func testEighteenUniqueSitesAndNoImplicitObservations() throws {
        let sites = PulseTraditionalRecord.Site.all
        XCTAssertEqual(sites.count, 18)
        XCTAssertEqual(Set(sites).count, 18)
        XCTAssertNil(PulseTraditionalRecord.Palpation(date: Date(), observer: .selfObservation, sites: [:]))
        let observation = try XCTUnwrap(PulseTraditionalRecord.Observation(felt: .unsure, terms: [], note: ""))
        let record = try XCTUnwrap(PulseTraditionalRecord.Palpation(date: Date(), observer: .selfObservation, sites: [sites[0]: observation]))
        XCTAssertEqual(record.sites.count, 1)
        XCTAssertEqual(try JSONDecoder().decode(PulseTraditionalRecord.Palpation.self, from: JSONEncoder().encode(record)), record)
    }
    func testUnknownTermsRejectedAndFourExamReferencesNotInvented() throws {
        XCTAssertNil(PulseTraditionalRecord.Observation(felt: nil, terms: ["假脉"], note: ""))
        XCTAssertNil(PulseTraditionalRecord.FourExam(date: Date(), observer: .selfObservation, notes: [:], opticalRecordID: nil, palpationRecordID: nil))
        let record = try XCTUnwrap(PulseTraditionalRecord.FourExam(date: Date(), observer: .selfObservation, notes: [.inquiry: "自述"], opticalRecordID: nil, palpationRecordID: nil))
        XCTAssertEqual(record.notes.count, 1)
        XCTAssertNil(record.opticalRecordID)
    }
}
