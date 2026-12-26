import XCTest
@testable import HealthCore

final class PPGPulseEstimatorTests: XCTestCase {
    private func frames(fps: Int = 30, signal: (Double) -> Double) -> [PPGCameraFrame] {
        (0..<(fps * 12)).map { i in
            let t = Double(i) / Double(fps) + 0.002 * sin(Double(i))
            return PPGCameraFrame(timestamp: t + 800, redLevel: signal(t), clippedFraction: 0)
        }
    }

    func testKnownPeriodWithBrightnessDriftAndUnevenTiming() throws {
        for fps in [24, 30, 60] {
            let input = frames(fps: fps) { 0.7 + 0.002 * $0 + 0.015 * cos(2 * .pi * $0 / 0.8) }
            let estimate = try XCTUnwrap(PPGPulseEstimator.estimate(input))
            XCTAssertEqual(estimate.beatsPerMinute, 75, accuracy: 2)
            XCTAssertTrue(estimate.intervals.allSatisfy { abs($0 - 0.8) < 0.05 })
        }
    }

    func testGradualContactChangeAndSingleImpulseAreRejected() {
        XCTAssertNil(PPGPulseEstimator.estimate(frames { 0.5 + $0 * 0.005 }))
        XCTAssertNil(PPGPulseEstimator.estimate(frames { (5...5.2).contains($0) ? 0.8 : 0.7 }))
    }

    func testMissingBeatAndLargeFrameGapRejectEntireEstimate() {
        let input = frames { t in
            0.7 + ((5.0...5.8).contains(t) ? 0 : 0.02 * cos(2 * .pi * t / 0.8))
        }
        XCTAssertNil(PPGPulseEstimator.estimate(input))
        let gapped = frames { 0.7 + 0.02 * cos(2 * .pi * $0 / 0.8) }.filter { !(805...806).contains($0.timestamp) }
        XCTAssertNil(PPGPulseEstimator.estimate(gapped))
    }

    func testUnstableHeadThenStableSegmentIsAccepted() throws {
        // Large-amplitude adjustment motion for the first 2.5 seconds, then a
        // clean 0.8 second period. The stable segment spans most of the window.
        let input = frames { t in
            t < 2.5 ? 0.5 + 0.1 * sin(2 * .pi * t / 0.3)
                    : 0.7 + 0.02 * cos(2 * .pi * t / 0.8)
        }
        let diagnosis = PPGPulseEstimator.diagnose(input)
        XCTAssertEqual(diagnosis.reasonCode, "E-OK")
        XCTAssertEqual(try XCTUnwrap(diagnosis.estimate).beatsPerMinute, 75, accuracy: 2)
        XCTAssertGreaterThanOrEqual(diagnosis.peakCount, 6)
        XCTAssertNotNil(diagnosis.intervalCV)
    }

    func testDiagnosisReportsReasonCodes() {
        XCTAssertEqual(PPGPulseEstimator.diagnose(frames { _ in 0.6 }).reasonCode, "E-QUALITY")
        let missing = frames { t in
            0.7 + ((5.0...5.8).contains(t) ? 0 : 0.02 * cos(2 * .pi * t / 0.8))
        }
        XCTAssertNil(PPGPulseEstimator.diagnose(missing).estimate)
    }

    func testGreenChannelSelectedWhenRedDrifts() throws {
        // Red drifts strongly with a weak pulse; green carries a clean pulse.
        let input = (0..<360).map { i -> PPGCameraFrame in
            let t = Double(i) / 30
            return PPGCameraFrame(
                timestamp: t + 800,
                redLevel: 0.4 + 0.02 * t + 0.001 * cos(2 * .pi * t / 0.8),
                clippedFraction: 0,
                greenLevel: 0.12 + 0.006 * cos(2 * .pi * t / 0.8),
                blueLevel: 0.13,
                contact: true)
        }
        let diagnosis = PPGPulseEstimator.diagnose(input)
        XCTAssertEqual(diagnosis.channel, "green")
        XCTAssertEqual(try XCTUnwrap(diagnosis.estimate).beatsPerMinute, 75, accuracy: 2)
    }
    func testConflictingAnalyzableChannelsRejectRatherThanChooseAmplitude() {
        let input = (0..<360).map { i -> PPGCameraFrame in
            let t = Double(i) / 30
            return PPGCameraFrame(timestamp: t, redLevel: 0.7 + 0.02 * cos(2 * .pi * t),
                clippedFraction: 0, greenLevel: 0.12 + 0.006 * cos(2 * .pi * t / 0.8))
        }
        let d = PPGPulseEstimator.diagnose(input)
        XCTAssertNil(d.estimate)
        XCTAssertEqual(d.reasonCode, "E-CHANNEL-CONFLICT")
    }
    func testAgreeingChannelsRetainExistingRate() throws {
        let input = (0..<360).map { i -> PPGCameraFrame in
            let t = Double(i) / 30
            return PPGCameraFrame(timestamp: t, redLevel: 0.7 + 0.02 * cos(2 * .pi * t / 0.8),
                clippedFraction: 0, greenLevel: 0.12 + 0.006 * cos(2 * .pi * t / 0.8 + 0.3))
        }
        XCTAssertEqual(try XCTUnwrap(PPGPulseEstimator.estimate(input)).beatsPerMinute, 75, accuracy: 2)
    }

}
