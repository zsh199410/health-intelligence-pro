import XCTest
@testable import HealthCore

final class PulseReportQualityTests: XCTestCase {

    func testTierGrading() {
        XCTAssertEqual(PulseReportQuality.tier(
            roundCount: 0, spread: nil, intervalCV: nil, coverage: nil),
            .unavailable)
        XCTAssertEqual(PulseReportQuality.tier(
            roundCount: 3, spread: 2, intervalCV: 0.04, coverage: 0.99), .high)
        // Single round never reaches high: no repeatability evidence.
        XCTAssertEqual(PulseReportQuality.tier(
            roundCount: 1, spread: nil, intervalCV: 0.03, coverage: 0.99),
            .medium)
        XCTAssertEqual(PulseReportQuality.tier(
            roundCount: 3, spread: 6, intervalCV: 0.04, coverage: 0.99), .low)
        XCTAssertEqual(PulseReportQuality.tier(
            roundCount: 3, spread: 2, intervalCV: 0.12, coverage: 0.99), .low)
        XCTAssertEqual(PulseReportQuality.tier(
            roundCount: 3, spread: 2, intervalCV: 0.04, coverage: 0.7), .low)
        XCTAssertEqual(PulseReportQuality.tier(
            roundCount: 3, spread: 4, intervalCV: 0.07, coverage: 0.92),
            .medium)
        // Invalid inputs are ignored, not treated as good or bad.
        XCTAssertEqual(PulseReportQuality.tier(
            roundCount: 3, spread: .nan, intervalCV: .nan, coverage: 2),
            .medium)
    }

    func testConsistency() {
        let good = PulseReportQuality.consistency(roundRates: [72, 74, 73])
        XCTAssertEqual(good?.median, 73)
        XCTAssertEqual(good?.spread, 2)
        XCTAssertEqual(good?.deviations, [-1, 1, 0])
        XCTAssertEqual(good?.gradeText, "三轮很一致")
        XCTAssertTrue(good?.textLines.first?.contains("轮间最大差 2") == true)

        let wide = PulseReportQuality.consistency(roundRates: [70, 78, 72])
        XCTAssertEqual(wide?.spread, 8)
        XCTAssertTrue(wide?.gradeText.contains("差异较大") == true)

        XCTAssertNil(PulseReportQuality.consistency(roundRates: [72]))
        XCTAssertNil(PulseReportQuality.consistency(roundRates: []))
        XCTAssertNil(PulseReportQuality.consistency(roundRates: [72, .nan, 73]))
    }

    func testWatchTrend() {
        // Absolute differences 8,7 then 2,1: delta = 1.5 - 7.5 = -6.
        let closer = PulseReportQuality.watchTrend(samples: [
            (80, 72), (79, 72), (74, 72), (73, 72)])
        XCTAssertEqual(closer?.sampleCount, 4)
        XCTAssertEqual(closer?.meanAbsoluteDifference ?? 0, 4.5, accuracy: 0.001)
        XCTAssertEqual(closer?.withinFiveCount, 2)
        XCTAssertEqual(closer?.trendDelta ?? 0, -6, accuracy: 0.001)
        XCTAssertTrue(closer?.textLines.joined().contains("更小") == true)

        let wider = PulseReportQuality.watchTrend(samples: [
            (73, 72), (74, 72), (80, 72), (81, 72)])
        XCTAssertTrue(wider?.textLines.joined().contains("更大") == true)

        let few = PulseReportQuality.watchTrend(samples: [(74, 72), (73, 72)])
        XCTAssertNil(few?.trendDelta)
        XCTAssertTrue(few?.textLines.joined().contains("满 4 次") == true)

        XCTAssertNil(PulseReportQuality.watchTrend(samples: [(74, 72)]))
        XCTAssertNil(PulseReportQuality.watchTrend(
            samples: [(.nan, 72), (74, .nan)]))
    }

    func testRetestReminder() {
        XCTAssertTrue(PulseReportQuality.retestReminder(
            tier: .low, historyCount: 5, daysSincePrevious: 1)
            .contains("今天"))
        XCTAssertTrue(PulseReportQuality.retestReminder(
            tier: .medium, historyCount: 1, daysSincePrevious: nil)
            .contains("明天"))
        XCTAssertTrue(PulseReportQuality.retestReminder(
            tier: .high, historyCount: 9, daysSincePrevious: 10)
            .contains("10 天"))
        XCTAssertTrue(PulseReportQuality.retestReminder(
            tier: .unavailable, historyCount: 0, daysSincePrevious: nil)
            .contains("现在"))
    }

    func testCarePlanQualityGrading() {
        let low = PulseCarePlan.generate(.init(
            primaryTendency: "气虚质", rate: 72, intervalCV: 0.12,
            coverage: 0.7, roundSpread: 8, roundCount: 3))
        XCTAssertTrue(low.qualityLines.first?.contains("偏低") == true)
        XCTAssertTrue(low.retestItems.first?.contains("信号质量偏低") == true)
        XCTAssertTrue(low.accuracyItems.contains { $0.contains("漏光") })
        XCTAssertTrue(low.textLines.joined().contains("信号质量：偏低"))
        // Plan is demoted in presentation, not hidden.
        XCTAssertEqual(low.careSections.count, 4)

        let high = PulseCarePlan.generate(.init(
            primaryTendency: "平和质", rate: 72, intervalCV: 0.04,
            coverage: 0.99, roundSpread: 2, roundCount: 3))
        XCTAssertTrue(high.qualityLines.first?.contains("信号质量：好") == true)
        XCTAssertTrue(high.retestItems.contains { $0.contains("不用马上重测") })

        // Legacy caller without quality inputs: rate counts as one
        // round, medium tier, no fabricated repeatability.
        let legacy = PulseCarePlan.generate(.init(
            primaryTendency: "平和质", rate: 72, intervalCV: 0.04))
        XCTAssertTrue(legacy.qualityLines.first?.contains("信号质量：中") == true)

        let none = PulseCarePlan.generate(.init())
        XCTAssertTrue(none.qualityLines.first?.contains("无有效采集") == true)
    }
}
