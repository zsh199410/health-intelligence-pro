import XCTest
@testable import HealthCore

final class PulseTCMReportContentTests: XCTestCase {
    func testMissingReferenceDoesNotSubstituteLatest() throws {
        let date = Date(timeIntervalSince1970: 100)
        let optical = PulseMeasurementSession.Optical(rate: 76, start: date, end: date.addingTimeInterval(12), peakCount: 13, coefficientOfVariation: 0.05, channel: "red", coverage: 0.95)
        let unrelated = PulseArchive.Entry(optical: optical, waveform: nil)
        let record = try XCTUnwrap(PulseTraditionalRecord.FourExam(date: date, observer: .selfObservation, notes: [.inquiry: "真实自述"], opticalRecordID: UUID(), palpationRecordID: nil))
        let result = PulseTCMReportContent(record: record, optical: unrelated, palpation: nil, constitution: nil)
        XCTAssertTrue(result.text.contains("真实自述"))
        XCTAssertTrue(result.text.contains("关联记录已移除或无法读取"))
        XCTAssertFalse(result.text.contains("脉率：76"))
        XCTAssertTrue(result.text.contains("望诊：未记录"))
    }
    func testManualSourceAndProfessionalConclusion() throws {
        let site = PulseTraditionalRecord.Site.all[0]
        let observation = try XCTUnwrap(PulseTraditionalRecord.Observation(felt: nil, terms: ["弦"], note: "人工记录"))
        let palpation = try XCTUnwrap(PulseTraditionalRecord.Palpation(date: Date(), observer: .clinicianReport, sites: [site: observation]))
        XCTAssertNil(PulseTraditionalRecord.FourExam(date: Date(), observer: .selfObservation, notes: [:], opticalRecordID: nil, palpationRecordID: nil, professionalConclusion: "专业结论"))
        let record = try XCTUnwrap(PulseTraditionalRecord.FourExam(date: Date(), observer: .clinicianReport, notes: [:], opticalRecordID: nil, palpationRecordID: palpation.id, professionalConclusion: "专业结论"))
        let result = PulseTCMReportContent(record: record, optical: nil, palpation: palpation, constitution: nil)
        XCTAssertTrue(result.text.contains("已记录位置：1/18"))
        XCTAssertTrue(result.text.contains("转录脉象：弦"))
        XCTAssertTrue(result.text.contains("未独立核验"))
    }
    func testOldFourExamDecodesWithoutNewOptionalFields() throws {
        let record = try XCTUnwrap(PulseTraditionalRecord.FourExam(date: Date(), observer: .selfObservation, notes: [.inquiry: "自述"], opticalRecordID: nil, palpationRecordID: nil))
        let data = try JSONEncoder().encode(record)
        let restored = try JSONDecoder().decode(PulseTraditionalRecord.FourExam.self, from: data)
        XCTAssertEqual(restored, record)
        XCTAssertNil(restored.constitutionRecordID)
        XCTAssertNil(restored.professionalConclusion)
    }
}
