import XCTest
@testable import HealthCore

final class PPGBuild65Tests: XCTestCase {
    // MARK: Torch policy

    func testAcquisitionFloorsTorchAtHalf() {
        // Normal fingertip red level must not step the torch down.
        XCTAssertEqual(PPGTorchPolicy.nextLevel(
            current: 0.35, meanRed: 0.8, meanClipped: 0, acquiring: true), 0.5)
        XCTAssertEqual(PPGTorchPolicy.nextLevel(
            current: 0.5, meanRed: 0.8, meanClipped: 0, acquiring: true), 0.5)
        XCTAssertEqual(PPGTorchPolicy.nextLevel(
            current: 0.1, meanRed: 0.45, meanClipped: 0, acquiring: true), 0.5)
    }

    func testSaturationProtectionStillStepsDown() {
        XCTAssertEqual(PPGTorchPolicy.nextLevel(
            current: 0.5, meanRed: 0.9, meanClipped: 0, acquiring: true), 0.35)
        XCTAssertEqual(PPGTorchPolicy.nextLevel(
            current: 0.5, meanRed: 0.6, meanClipped: 0.2, acquiring: true), 0.35)
    }

    func testPositioningKeepsAdaptiveLevels() {
        XCTAssertEqual(PPGTorchPolicy.nextLevel(
            current: 0.2, meanRed: 0.3, meanClipped: 0, acquiring: false), 0.35)
        XCTAssertEqual(PPGTorchPolicy.nextLevel(
            current: 0.35, meanRed: 0.85, meanClipped: 0, acquiring: false), 0.2)
        XCTAssertEqual(PPGTorchPolicy.nextLevel(
            current: 0.2, meanRed: 0.6, meanClipped: 0, acquiring: false), 0.2)
    }

    // MARK: Channel selection

    private func pulseFrames(contrastAmplitude: Double = 0) -> [PPGCameraFrame] {
        (0..<289).map { index in
            let t = Double(index) / 24
            let pulse = sin(2 * .pi * 1.15 * t)
            return PPGCameraFrame(
                timestamp: t,
                redLevel: 0.45 + 0.004 * pulse,
                clippedFraction: 0,
                spatialContrast: SIMD2(contrastAmplitude * sin(2 * .pi * 0.23 * t + 1), 0),
                greenLevel: 0.10 + 0.002 * pulse,
                // Blue carries only slow drift at a tiny mean level, which
                // used to win on relative swing and yield too few peaks.
                blueLevel: 0.05 + 0.015 * sin(2 * .pi * t / 12),
                contact: true)
        }
    }

    func testBlueDriftDoesNotBeatRedPulse() throws {
        let diagnosis = PPGPulseEstimator.diagnose(pulseFrames())
        let estimate = try XCTUnwrap(diagnosis.estimate)
        XCTAssertEqual(estimate.beatsPerMinute, 69, accuracy: 3)
        XCTAssertNotEqual(diagnosis.channel, "blue")
    }

    // MARK: Q-CONTACT

    func testUncorrelatedContrastWithPeriodicPulseIsRetained() {
        // Contrast energy above the old 0.64 ratio but uncorrelated with
        // the common signal and a strongly periodic pulse present.
        XCTAssertEqual(PPGCaptureQuality.assess(pulseFrames(contrastAmplitude: 0.007)),
                       .readyForAnalysis)
    }

    func testDwarfingContrastStillRejects() {
        XCTAssertEqual(PPGCaptureQuality.assess(pulseFrames(contrastAmplitude: 0.03)),
                       .unstableContact)
    }

    func testPeriodicityScore() {
        let sine = (0..<288).map { sin(2 * .pi * 1.15 * Double($0) / 24) }
        XCTAssertGreaterThan(PPGCaptureQuality.periodicity(sine, fps: 24), 0.8)
        let drift = (0..<288).map { Double($0) / 288 }
        XCTAssertLessThan(PPGCaptureQuality.periodicity(drift, fps: 24), 0.45)
    }
}
