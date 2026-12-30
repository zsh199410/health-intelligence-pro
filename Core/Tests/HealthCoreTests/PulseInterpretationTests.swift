import XCTest
@testable import HealthCore

final class PulseInterpretationTests: XCTestCase {
    func testFullInputsKeepNumbersVerbatim() {
        let result = PulseInterpretation.generate(.init(
            rate: 72, intervalCV: 0.04, relativeAmplitude: 0.02,
            riseSeconds: 0.15, widthSeconds: 0.25, adjacentSimilarity: 0.95,
            tendencyPrimary: "平和质", tendencySecondary: "气虚质",
            tendencyScore: 68, tendencyReasons: ["脉率适中"],
            restingHeartRate: 62, hrvSDNN: 48, respiratoryRate: 15,
            oxygenSaturation: 98, sleepHours: 7.6,
            baselineDifference: 3, baselineDays: 14))
        let joined = result.paragraphs.joined(separator: "\n")
        XCTAssertTrue(joined.contains("72 次/分"))
        XCTAssertTrue(joined.contains("4%"))
        XCTAssertTrue(joined.contains("平和质"))
        XCTAssertTrue(joined.contains("62 次/分"))
        XCTAssertTrue(joined.contains("7.6 小时"))
        XCTAssertTrue(result.missingItems.isEmpty)
        XCTAssertTrue(result.factLines.contains("本次光学脉率 72 次/分"))
    }

    func testMissingInputsAreNamedNotInvented() {
        let result = PulseInterpretation.generate(.init(rate: 80))
        let joined = result.paragraphs.joined(separator: "\n")
        XCTAssertTrue(joined.contains("80 次/分"))
        XCTAssertTrue(result.missingItems.contains("波形形态"))
        XCTAssertTrue(result.missingItems.contains("体质倾向"))
        XCTAssertTrue(result.missingItems.contains("静息心率"))
        XCTAssertTrue(result.missingItems.contains("睡眠"))
        XCTAssertFalse(joined.contains("血氧 9"))
        XCTAssertFalse(result.factLines.contains { $0.contains("HRV") })
    }

    func testNoRateStillHonest() {
        let result = PulseInterpretation.generate(.init(restingHeartRate: 60))
        XCTAssertTrue(result.missingItems.contains("本次脉率"))
        XCTAssertTrue(result.paragraphs.joined().contains("没有有效脉率"))
        XCTAssertTrue(result.paragraphs.joined().contains("60 次/分"))
    }

    func testInvalidValuesTreatedAsMissing() {
        let result = PulseInterpretation.generate(.init(
            rate: .nan, oxygenSaturation: 120, sleepHours: -1))
        XCTAssertTrue(result.missingItems.contains("本次脉率"))
        XCTAssertTrue(result.missingItems.contains("血氧"))
        XCTAssertTrue(result.missingItems.contains("睡眠"))
    }
}
