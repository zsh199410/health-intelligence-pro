import XCTest
@testable import HealthCore

final class PulseRateReferenceReviewTests: XCTestCase {
    private let t = Date(timeIntervalSince1970: 1000)
    private typealias R = PulseRateReferenceReview
    private func round(_ offset: Double, duration: Double = 30) -> PulseMeasurementSession.Optical {
        let d = t.addingTimeInterval(offset)
        return .init(rate: 72, start: d, end: d.addingTimeInterval(duration), peakCount: 35,
            coefficientOfVariation: 0.04, channel: "red", coverage: 0.96, hand: .left)
    }
    private func ref(_ kind: R.Kind, _ start: Double, _ end: Double, rate: Double = 75,
                     source: PulseEvidenceReview.Source = .watch, id: UUID = UUID()) -> R.Reference {
        .init(id: id, kind: kind, rate: rate, start: t.addingTimeInterval(start), end: t.addingTimeInterval(end),
            source: source, sourceLabel: "Apple Watch")
    }
    func testExactWindowAndIndependentRateDifference() throws {
        let a = try XCTUnwrap(PulseAssessment(precision: false, outcome: .accepted, rounds: [round(0, duration: 12)], date: t.addingTimeInterval(30)))
        let heart = ref(.heartRate, 5, 5)
        let longECG = ref(.ecg, 0, 30)
        let results = R.matches(a, references: [heart, longECG])
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results.first { $0.reference.id == heart.id }?.relation, .inside)
        XCTAssertEqual(results.first { $0.reference.id == longECG.id }?.relation, .independent)
        XCTAssertTrue(results.allSatisfy { $0.absoluteDifference == 3 })
        let shortECG = ref(.ecg, 0, 12)
        XCTAssertEqual(R.matches(a, references: [shortECG]).first?.relation, .similarWindow)
    }
    func testReferenceCannotBeReusedAcrossThreeRoundsAndTimeNotRateChooses() throws {
        let a = try XCTUnwrap(PulseAssessment(precision: true, outcome: .accepted, rounds: [round(0),round(45),round(90)], date: t.addingTimeInterval(130)))
        let h = ref(.heartRate, 60, 60, rate: 100)
        let closerNumerically = ref(.heartRate, 61, 61, rate: 72)
        let results = R.matches(a, references: [h, h, closerNumerically])
        XCTAssertEqual(Set(results.map { $0.reference.id }).count, results.count)
        XCTAssertEqual(results.first { $0.roundIndex == 1 }?.reference.id, h.id)
        let single = R.matches(a, references: [h])
        XCTAssertEqual(single.count, 1)
        XCTAssertEqual(single.first?.roundIndex, 1)
    }
    func testInvalidFutureOtherSourceAndConflictingIDsExcluded() throws {
        let a = try XCTUnwrap(PulseAssessment(precision: false, outcome: .accepted, rounds: [round(0)], date: t.addingTimeInterval(31)))
        let other = ref(.heartRate, 10, 10, source: .healthKit)
        let future = ref(.heartRate, 35, 35)
        let old = ref(.ecg, -900, -870)
        let id = UUID()
        let conflicting = [ref(.heartRate, 10, 10, id: id), ref(.heartRate, 10, 10, rate: 70, id: id)]
        XCTAssertTrue(R.matches(a, references: [other, future, old] + conflicting).isEmpty)
        let rejected = try XCTUnwrap(PulseAssessment(precision: false, outcome: .rejected, rounds: [], date: t))
        XCTAssertTrue(R.matches(rejected, references: [ref(.heartRate, 0, 0)]).isEmpty)
    }
}
