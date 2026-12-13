import XCTest
@testable import HealthCore

final class PulseConstitutionTendencyTests: XCTestCase {
    func testBalancedMeasurementsPointToPingHe() {
        let result = PulseConstitutionTendency.evaluate(.init(
            rate: 70, intervalCV: 0.04, restingHeartRate: 62, hrvSDNN: 48,
            respiratoryRate: 15, oxygenSaturation: 98, sleepHours: 7.6, steps: 9000))
        XCTAssertEqual(result?.primary.name, "平和质")
        XCTAssertEqual(result?.scores.count, 9)
    }

    func testFastPulseLowHRVShortSleepPointsToYinXuOrQiYu() {
        let result = PulseConstitutionTendency.evaluate(.init(
            rate: 96, intervalCV: 0.11, restingHeartRate: 82, hrvSDNN: 18,
            respiratoryRate: 20, sleepHours: 5.4))
        XCTAssertTrue(["阴虚质", "气郁质", "气虚质"].contains(result?.primary.name ?? ""))
        XCTAssertFalse(result?.primary.reasons.isEmpty ?? true)
    }

    func testSlowPulseLowTemperaturePointsToYangXu() {
        let result = PulseConstitutionTendency.evaluate(.init(
            rate: 54, intervalCV: 0.06, restingHeartRate: 52,
            bodyTemperature: 36.0))
        XCTAssertEqual(result?.primary.name, "阳虚质")
    }

    func testWaveformShapeAndQuestionnaireCalibration() {
        let weak = PulseConstitutionTendency.evaluate(.init(
            rate: 66, intervalCV: 0.05, relativeAmplitude: 0.005,
            riseSeconds: 0.26, widthSeconds: 0.38, adjacentSimilarity: 0.7))
        XCTAssertTrue(["阳虚质", "气虚质", "痰湿质"].contains(weak?.primary.name ?? ""))
        let calibrated = PulseConstitutionTendency.evaluate(.init(
            rate: 72, intervalCV: 0.05, questionnairePrimary: "气郁质"))
        let plain = PulseConstitutionTendency.evaluate(.init(rate: 72, intervalCV: 0.05))
        let calibratedScore = calibrated?.scores.first { $0.name == "气郁质" }?.score ?? 0
        let plainScore = plain?.scores.first { $0.name == "气郁质" }?.score ?? 0
        XCTAssertEqual(calibratedScore - plainScore, 12, accuracy: 0.001)
    }

    func testHistorySummaryNeedsThreeMeasurements() {
        XCTAssertNil(PulseConstitutionTendency.historySummary([(70, 0.04), (72, 0.04)]))
        let summary = PulseConstitutionTendency.historySummary(
            [(70, 0.04), (71, 0.03), (96, 0.11), (69, 0.04)])
        XCTAssertEqual(summary?.name, "平和质")
        XCTAssertEqual(summary?.total, 4)
    }

    func testInvalidRateReturnsNilAndTeBingStaysCapped() {
        XCTAssertNil(PulseConstitutionTendency.evaluate(.init(rate: 10, intervalCV: 0.05)))
        let result = PulseConstitutionTendency.evaluate(.init(rate: 72, intervalCV: 0.05))
        let teBing = result?.scores.first { $0.name == "特禀质" }
        XCTAssertLessThanOrEqual(teBing?.score ?? 100, 25)
        XCTAssertTrue(result?.textLines.first?.contains("非国标判定") ?? false)
    }
}
