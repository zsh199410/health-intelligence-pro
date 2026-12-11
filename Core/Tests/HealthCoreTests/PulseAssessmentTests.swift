import XCTest
@testable import HealthCore

final class PulseAssessmentTests: XCTestCase {
    private let t = Date(timeIntervalSince1970: 1800000000)
    private func round(_ rate: Double, _ offset: Double = 0) -> PulseMeasurementSession.Optical {
        .init(rate: rate, start: t.addingTimeInterval(offset), end: t.addingTimeInterval(offset+30),
              peakCount: 20, coefficientOfVariation: 0.05, channel: "green", coverage: 0.96, hand: .left)
    }
    func testSeriesAndInconsistentResults() {
        let good = [round(70),round(72,45),round(73,90)]
        let bad = [round(60),round(72,45),round(73,90)]
        let now = t.addingTimeInterval(140)
        XCTAssertEqual(PulseAssessment(precision:true,outcome:.accepted,rounds:good,date:now)?.rate,72)
        XCTAssertNil(PulseAssessment(precision:true,outcome:.accepted,rounds:bad,date:now))
        let result = PulseAssessment(precision:true,outcome:.inconsistent,rounds:bad,date:now)
        XCTAssertNil(result?.rate)
        XCTAssertEqual(result?.spread,13)
    }
    func testFailureAndFutureDataCannotBecomeResults() {
        XCTAssertNil(PulseAssessment(precision:false,outcome:.rejected,rounds:[round(70)],date:t.addingTimeInterval(40)))
        XCTAssertNil(PulseAssessment(precision:false,outcome:.accepted,rounds:[round(70)],date:t))
        XCTAssertNil(PulseAssessment(precision:false,outcome:.stopped,rounds:[],date:t)?.rate)
    }
    func testRestGapAndTimeClassification() throws {
        let result = try XCTUnwrap(PulseAssessment(precision:true,outcome:.accepted,
            rounds:[round(70),round(71,45),round(72,90)],date:t.addingTimeInterval(140)))
        XCTAssertEqual(result.relation(start:t,end:t.addingTimeInterval(15),recentHours:24),.overlap)
        let gap = t.addingTimeInterval(35)
        XCTAssertEqual(result.relation(start:gap,end:gap,recentHours:24),.recent)
        let old = t.addingTimeInterval(-3*86400)
        XCTAssertEqual(result.relation(start:old,end:old,recentHours:24),.older)
        XCTAssertEqual(result.relation(start:t,end:t.addingTimeInterval(200),recentHours:24),.invalid)
        XCTAssertEqual(result.relation(start:t,end:t,recentHours:24,allowOverlap:false),.recent)
    }
    func testBaselineUsesDistinctDaysAndSameSource() throws {
        let calendar = Calendar(identifier:.gregorian)
        let day = calendar.startOfDay(for:t)
        let current = PulseHealthTrend.Point(id:UUID(),start:t,end:t,value:70,source:"A")
        let prior = (1...7).map { n -> PulseHealthTrend.Point in
            let d = calendar.date(byAdding:.day,value:-n,to:day)!.addingTimeInterval(600)
            return .init(id:UUID(),start:d,end:d,value:60+Double(n),source:"A")
        }
        let b = try XCTUnwrap(PulseAssessmentBaseline(current:current,prior:prior,calendar:calendar))
        XCTAssertEqual(b.days,7); XCTAssertEqual(b.median,64); XCTAssertEqual(b.difference,6)
        XCTAssertNil(PulseAssessmentBaseline(current:current,prior:Array(repeating:prior[0],count:20),calendar:calendar))
        XCTAssertNil(PulseAssessmentBaseline(current:current,prior:prior.map {
            .init(id:$0.id,start:$0.start,end:$0.end,value:$0.value,source:"B")
        },calendar:calendar))
    }
}
