import XCTest
@testable import HealthCore

final class PPGBuild72Tests: XCTestCase {
    private func frames(
        red: (Double) -> Double,
        green: (Double) -> Double = { _ in 0 },
        blue: (Double) -> Double = { _ in 0 }
    ) -> [PPGCameraFrame] {
        (0..<360).map { i in
            let t = Double(i) / 30
            return PPGCameraFrame(
                timestamp: t + 800, redLevel: red(t), clippedFraction: 0,
                greenLevel: green(t), blueLevel: blue(t), contact: true)
        }
    }

    /// Red and green corroborate at 75/min; blue alone locks onto a
    /// different periodicity. A lone dissenter must not veto the pair,
    /// while the existing two-channel conflict test still rejects.
    func testLoneBlueDissenterDoesNotVetoAgreeingRedGreen() throws {
        let input = frames(
            red: { 0.7 + 0.02 * cos(2 * .pi * $0 / 0.8) },
            green: { 0.12 + 0.006 * cos(2 * .pi * $0 / 0.8) },
            blue: { 0.13 + 0.01 * cos(2 * .pi * $0 / 0.5) })
        let diagnosis = PPGPulseEstimator.diagnose(input)
        XCTAssertNotEqual(diagnosis.reasonCode, "E-CHANNEL-CONFLICT")
        XCTAssertEqual(try XCTUnwrap(diagnosis.estimate).beatsPerMinute, 75, accuracy: 2)
        XCTAssertNotEqual(diagnosis.channel, "blue")
    }

    /// Saturated-flat red with a live green pulsation is not a flat signal.
    func testFlatRedWithLiveGreenIsAnalyzable() throws {
        let input = frames(
            red: { _ in 0.92 },
            green: { 0.10 + 0.006 * cos(2 * .pi * $0 / 0.8) })
        XCTAssertEqual(PPGCaptureQuality.assess(input), .readyForAnalysis)
        let diagnosis = PPGPulseEstimator.diagnose(input)
        XCTAssertEqual(diagnosis.channel, "green")
        XCTAssertEqual(try XCTUnwrap(diagnosis.estimate).beatsPerMinute, 75, accuracy: 2)
    }

    /// Truly flat in every channel still rejects.
    func testAllChannelsFlatStillRejects() {
        let input = frames(red: { _ in 0.92 }, green: { _ in 0.10 })
        XCTAssertEqual(PPGCaptureQuality.assess(input), .flatSignal)
    }

    /// Accepted diagnosis reports the stable segment bounds so contact
    /// can be judged over the segment actually reported.
    func testAcceptedDiagnosisReportsSegmentBounds() throws {
        let input = frames(red: { 0.7 + 0.02 * cos(2 * .pi * $0 / 0.8) })
        let diagnosis = PPGPulseEstimator.diagnose(input)
        XCTAssertNotNil(diagnosis.estimate)
        let start = try XCTUnwrap(diagnosis.segmentStartTime)
        let end = try XCTUnwrap(diagnosis.segmentEndTime)
        XCTAssertGreaterThan(end, start)
        XCTAssertGreaterThanOrEqual(start, 800)
        XCTAssertLessThanOrEqual(end, 812)
    }
}
